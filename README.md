# Production-Style GitOps Microservices Platform on AWS EKS

[![CI](https://github.com/abdiarale86/aws-eks-gitops-microservices-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/abdiarale86/aws-eks-gitops-microservices-platform/actions/workflows/ci.yml)

A secure, GitOps-managed Amazon EKS platform running Google's Online Boutique
(11 gRPC microservices). Terraform builds AWS, Argo CD deploys everything from
Git, and **the cluster only runs images that this repository's pipeline built,
scanned, signed and described with an SBOM.** Anything else is rejected at
admission, even if someone applies it by hand with `kubectl`.

## The problem

Typical Kubernetes setups trust whatever image they're given:

- Pipelines push with long-lived AWS keys stored in CI.
- Nothing proves an image came from your pipeline, or what's inside it.
- Images come straight from Docker Hub.
- Anyone with `kubectl` access can bypass the pipeline entirely.
- Every pod can borrow the node's IAM role through instance metadata.

## What this platform does about it

```mermaid
flowchart LR
  subgraph ci["GitHub Actions (main only)"]
    direction TB
    gates["Security gates<br/>gitleaks · Semgrep · checkov · tflint<br/>kubeconform · Kyverno tests"]
    build["Build → Trivy<br/>(block fixable CRITICAL)"]
    sign["Syft SBOM →<br/>cosign keyless sign + attest → verify"]
    build --> sign
  end
  sign -- "OIDC role,<br/>no stored keys" --> ecr[("Amazon ECR<br/>immutable tags")]
  sign -- "commit digest" --> git[("values-dev.yaml")]
  git --> argo["Argo CD"]
  argo --> kyverno{"Kyverno admission<br/>signed by CI? SBOM?<br/>our registry? hardened?"}
  kyverno -- yes --> eks["EKS · Online Boutique"]
  kyverno -- no --> reject["Rejected"]
  ecr -. "Pod Identity,<br/>read-only" .-> kyverno
```

| Layer | Controls |
| --- | --- |
| **Supply chain** | Trivy gate · Syft CycloneDX SBOM · Sigstore keyless signing (no keys to leak) · SBOM attestation · third-party images mirrored into ECR and signed · every GitHub Action pinned to a commit SHA |
| **Admission** | Kyverno 1.20 CEL policies: valid signature from this repo's `main` workflows, signed SBOM, ECR-only images, no `:latest`, non-root, read-only root filesystem, no privilege escalation, capabilities dropped, resource limits |
| **Identity** | GitHub OIDC (role trusted for this repo's `main` only) · EKS access entries, no hidden creator admin · EKS Pod Identity per controller · pods blocked from instance metadata (IMDSv2 hop limit 1) |
| **Network** | Private nodes · default-deny NetworkPolicies, each service admits only its callers · API endpoint restricted by CIDR · VPC flow logs · locked-down default security group |
| **Data** | KMS envelope encryption for Secrets and control-plane logs · encrypted gp3 volumes · versioned, HTTPS-only Terraform state |
| **Operations** | Argo CD app-of-apps with sync waves · HPA + PDB · Prometheus, Grafana, Alertmanager with platform-specific alerts · rollback = `git revert` |

## Proof it works

Deployed to a real AWS account, then torn down. Full write-up with the
problems hit along the way: [abdiarale.com/projects/eks-gitops-platform](https://abdiarale.com/projects/eks-gitops-platform).

**Admission control.** A Docker Hub image, an unsigned image from our own ECR, and a signed image running as root are all rejected:

![Kyverno rejecting three bad workloads](docs/images/admission.png)

**The Trivy gate.** It blocked redis 7.4.6 (6 fixable CRITICAL CVEs) and 10 of 11 upstream images until they were patched:

![Trivy blocking redis 7.4.6-alpine](docs/images/trivy.png)

| Argo CD: 8 apps Healthy + Synced | The app, from ALB to every service |
| --- | --- |
| ![Argo CD applications](docs/images/argocd-apps.jpg) | ![Argo CD resource tree](docs/images/argocd-tree.jpg) |
| **Build: 11 services signed and released** | **Grafana: per-pod CPU and memory** |
| ![GitHub Actions build](docs/images/github-build.jpg) | ![Grafana dashboard](docs/images/grafana.jpg) |

![Online Boutique running on EKS](docs/images/shop-live.jpg)

## Key decisions

| Decision | Why | ADR |
| --- | --- | --- |
| **Kyverno, with its CEL policy types** | Native cosign keyless and attestation verification, which Gatekeeper and ValidatingAdmissionPolicy lack. Kyverno 1.20 removed the legacy `ClusterPolicy` engine, so the policies use `ImageValidatingPolicy`/`ValidatingPolicy`. | [0003](docs/decisions/0003-kyverno-cel-policies-for-admission-control.md) |
| **Keyless signing over key pairs** | No private key to store, rotate or leak. The trusted identity is exact: this repo + workflow file + `refs/heads/main`, so a fork or feature branch cannot produce an admissible image. | [0004](docs/decisions/0004-keyless-signing-and-sbom-attestations.md) |
| **Verify in the pipeline *and* at admission** | Pipeline checks catch mistakes early; admission control stops anything that bypasses the pipeline. | [0003](docs/decisions/0003-kyverno-cel-policies-for-admission-control.md) |
| **EKS Pod Identity over IRSA, IMDS blocked** | One role per service account, with no cluster-specific OIDC URLs in trust policies. Blocking IMDS means a workload can't fall back to the node role. | [0002](docs/decisions/0002-eks-pod-identity-over-irsa.md) |
| **ECR `IMMUTABLE_WITH_EXCLUSION`** | Release tags can never be overwritten, but cosign's `sha256-*` signature tags can still be updated. A fully immutable repo would reject the SBOM attestation. | [0005](docs/decisions/0005-ecr-immutable-tags-with-exclusion.md) |
| **Mirror third-party images** | Lets the cluster demand "ECR only, signed by us" with no exceptions, and removes Docker Hub rate limits and availability from the critical path. | [0004](docs/decisions/0004-keyless-signing-and-sbom-attestations.md) |
| **Argo CD bootstrapped by script, not Terraform** | Keeps Terraform state free of cluster API coupling. CI never touches the cluster; it commits digests and Argo CD deploys them. | [0006](docs/decisions/0006-gitops-bootstrap-and-app-of-apps.md) |
| **S3-native state locking** | No DynamoDB table needed (Terraform ≥ 1.10). | [0001](docs/decisions/0001-use-s3-native-terraform-state-locking.md) |

## Repository layout

```text
infrastructure/
  bootstrap/terraform-state/   S3 state bucket (once per account)
  modules/                     vpc · eks · ecr · iam (GitHub OIDC) · eks-addons (Pod Identity)
  environments/dev/            wires the modules together
helm/online-boutique/          hardened chart: digests, NetworkPolicies, HPA, PDB, ALB Ingress
policies/kubernetes/           Kyverno policies (chart) + CLI tests
gitops/
  bootstrap/                   Argo CD values + root Application
  applications/dev/            app-of-apps: platform components and the app
  platform/                    values for Kyverno, LB controller, Prometheus, storage
.github/workflows/             ci.yml · build.yml · mirror.yml
scripts/                       bootstrap-state · bootstrap-argocd · CI helpers
docs/                          architecture · ci-cd · security · observability · DR · troubleshooting · ADRs
src/, protos/                  Online Boutique source (Google, Apache 2.0)
```

## Deploy it

**Cost:** roughly **US$0.45 per hour (~$11 per day)** in `ca-central-1`: the
EKS control plane, 3 × m7i-flex.large, a NAT gateway and an ALB. Destroy it when
you're not using it.

**Prerequisites:** AWS CLI (logged in), Terraform ≥ 1.15, kubectl, Helm.

```bash
# 1. Once per AWS account: create the Terraform state bucket
make bootstrap-state

# 2. Configure: copy the example and set your IP and IAM ARN
cp infrastructure/environments/dev/terraform.tfvars.example infrastructure/environments/dev/terraform.tfvars
#    public_access_cidrs = ["<curl -s https://checkip.amazonaws.com>/32"]
#    admin_principal_arn = "<aws sts get-caller-identity --query Arn --output text>"

# 3. Build AWS (about 20 minutes)
make init plan
make apply

# 4. Let GitHub Actions push images: add the repository variable
#    AWS_IMAGE_PUBLISHER_ROLE_ARN = $(terraform -chdir=infrastructure/environments/dev output -raw ci_image_publisher_role_arn)
#    then run the "Mirror" workflow, and "Build" with services = all

# 5. Hand the cluster to GitOps
make kubeconfig
make bootstrap-argocd
kubectl -n argocd get applications -w

# 6. Shop
make shop-url
```

Prove the security controls with the commands in
[docs/security.md](docs/security.md#prove-the-admission-controls-work):
Docker Hub images, unsigned images and root containers are all refused.

**Tear down:** `make destroy`. It deletes the Argo CD apps first, so the ALB
is removed before Terraform destroys the VPC.

## Run the checks locally

```bash
make lint          # terraform validate, helm lint, Kyverno tests
make policy-test   # Kyverno CLI tests + the chart checked against every policy
```

## Roadmap

- `prod` environment (multi-NAT, 3 Kyverno replicas, private API endpoint via VPN)
- SLSA build provenance attestations, verified at admission
- Argo Rollouts canary releases for the frontend
- External Secrets Operator with AWS Secrets Manager

## Credits

Application source: [Google Online Boutique](https://github.com/GoogleCloudPlatform/microservices-demo)
(Apache 2.0, see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)). The
platform (infrastructure, pipelines, policies, GitOps and docs) is original
work by [Abdi Arale](https://abdiarale.com).
