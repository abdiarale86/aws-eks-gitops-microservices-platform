# Disaster recovery

The platform is designed to be rebuilt rather than repaired: every piece of
configuration lives in Git, and the only durable state is Terraform state and
container images.

| Asset | Where it lives | Recovery |
| --- | --- | --- |
| AWS infrastructure | Terraform code + versioned S3 state | `make plan && make apply` |
| Cluster configuration | `gitops/` and `helm/` in Git | `make bootstrap-argocd`; Argo CD restores everything |
| Application versions | Digests in `values-dev.yaml` | Revert the commit to roll back |
| Images, signatures, SBOMs | ECR (with Rekor log entries) | Re-run Build / Mirror if a repository is lost |
| Terraform state | S3 with versioning | Restore a previous object version |
| Cart data | Redis `emptyDir` | Disposable by design in this demo |
| Metrics | Prometheus on gp3 (3 days) | Disposable; dashboards come from Git |

## Rebuild the whole environment

```bash
make plan && make apply      # VPC, EKS, ECR, IAM (~20 minutes)
make kubeconfig
make bootstrap-argocd        # Argo CD installs the platform and the app
```

Images already in ECR are reused, so the shop comes back without a rebuild.

## Roll back a release

```bash
git log --oneline -- helm/online-boutique/values-dev.yaml
git revert <commit>          # Argo CD redeploys the previous digests
git push
```

## Restore Terraform state

```bash
aws s3api list-object-versions --bucket <state bucket> --prefix dev/terraform.tfstate
aws s3api get-object --bucket <state bucket> --key dev/terraform.tfstate \
  --version-id <version> terraform.tfstate.restored
```
