# Security

## Threats and controls

| Threat | Control | Where |
| --- | --- | --- |
| A tampered or unknown image runs in the cluster | Kyverno `ImageValidatingPolicy`: keyless signature by this repo's `main` workflows + signed CycloneDX SBOM; tag rewritten to verified digest | `policies/kubernetes`, ADR 0003/0004 |
| Image pulled from a public registry | Kyverno: images only from the project ECR; third-party images mirrored and signed | `restrict-image-registries`, `mirror.yml` |
| Known-exploitable CVE shipped | Trivy blocks fixable CRITICAL vulnerabilities before push; ECR scan on push | `build.yml`, `modules/ecr` |
| Long-lived cloud keys leak from CI | GitHub OIDC; role trusted only for `repo:…:ref:refs/heads/main` | `modules/iam` |
| Secrets committed to Git | gitleaks over full history on every PR | `ci.yml` |
| Compromised GitHub Action or CLI download | Actions pinned to commit SHAs; tools checksum-verified | `.github/workflows`, `scripts/ci` |
| A container escapes or escalates | Non-root, read-only root FS, no privilege escalation, all capabilities dropped, seccomp RuntimeDefault; enforced by Kyverno | Helm chart, `require-pod-hardening` |
| A pod borrows the node's IAM role | IMDSv2 with hop limit 1; per-workload roles through EKS Pod Identity | `modules/eks`, ADR 0002 |
| Lateral movement between services | Default-deny NetworkPolicy; each service admits only its callers; VPC CNI enforcement enabled | Helm chart `networkpolicies.yaml` |
| Kubernetes Secrets read from etcd | KMS envelope encryption | `modules/eks` |
| Open Kubernetes API | Public endpoint limited to `public_access_cidrs`; Terraform refuses an empty list or `0.0.0.0/0` | `modules/eks` preconditions |
| Hidden admin access | Access entries only; the identity running Terraform gets no implicit admin | `modules/eks` |
| Infrastructure misconfiguration | checkov, tflint and Semgrep on every PR; every suppression justified inline | `ci.yml` |

## Prove the admission controls work

With the platform running:

```bash
# 1. Docker Hub image: rejected by restrict-image-registries
kubectl -n online-boutique run test --image=nginx:1.27

# 2. Image in our registry but not signed by CI: rejected by verify-image-signatures
REG=$(terraform -chdir=infrastructure/environments/dev output -raw ecr_registry)
docker pull busybox:1.36 && docker tag busybox:1.36 $REG/online-boutique/frontend:unsigned-test
aws ecr get-login-password --region ca-central-1 | docker login -u AWS --password-stdin $REG
docker push $REG/online-boutique/frontend:unsigned-test
kubectl -n online-boutique run test --image=$REG/online-boutique/frontend:unsigned-test

# 3. A root container: rejected by require-pod-hardening
kubectl -n online-boutique apply -f policies/kubernetes/tests/resources.yaml
```

Each command is refused with the policy's message. Screenshot these for the
write-up.
