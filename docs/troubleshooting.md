# Troubleshooting

### Argo CD shows `online-boutique` as failed: "image.tag or image.digest must be set"
No images have been released yet. Run the **Mirror** workflow (for redis) and
the **Build** workflow with `services: all`. Each commits digests to
`helm/online-boutique/values-dev.yaml`, and Argo CD syncs automatically.

### Pods rejected with "Image is not signed by this repository's CI"
The image was pushed by something other than `build.yml`/`mirror.yml` on
`main`. Check the signer identity:
```bash
cosign verify <image@digest> --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  --certificate-identity-regexp '.*' | jq -r '.[0].optional.Subject'
```

### Kyverno cannot read signatures from ECR (`401`/`403` in Kyverno logs)
The Pod Identity association is for `kyverno/kyverno-admission-controller`.
Confirm the service account name and that the `eks-pod-identity-agent`
add-on is running:
```bash
kubectl -n kyverno get sa kyverno-admission-controller
aws eks list-pod-identity-associations --cluster-name gitops-dev-eks
```

### No ALB is created for the Ingress
Check the controller logs. It must find the VPC by tag, because pods cannot
use IMDS:
```bash
kubectl -n kube-system logs deploy/aws-load-balancer-controller | tail
```
Public subnets need the tag `kubernetes.io/role/elb = 1` (set by the VPC module).

### Prometheus or Grafana PVCs stuck in `Pending`
The EBS CSI driver add-on or the `gp3` StorageClass is missing:
```bash
kubectl get storageclass
kubectl -n kube-system get pods -l app.kubernetes.io/name=aws-ebs-csi-driver
```

### `terraform plan` fails with `403` on the state bucket
The backend points at another AWS account's bucket. The bucket name contains
the account ID. Run `aws sts get-caller-identity`, update both backend blocks,
then `make bootstrap-state` in a fresh account.

### `terraform apply` refuses: "public_access_cidrs must list at least one CIDR"
Set `public_access_cidrs = ["<your ip>/32"]` in `terraform.tfvars`
(`curl -s https://checkip.amazonaws.com`).

### `kubectl` gets `Unauthorized` after the cluster is created
Your IAM identity must match `admin_principal_arn`. Terraform deliberately
does not give the creating identity hidden admin rights.

### Node group stuck in `CREATING`, no EC2 instances
Check the Auto Scaling group's activity history:
```bash
aws autoscaling describe-scaling-activities --auto-scaling-group-name <eks-...> --max-items 3
```
`The specified instance type is not eligible for Free Tier` means the AWS
account is on the Free plan. Use a free-tier eligible type such as
`m7i-flex.large` (the default), or upgrade the account to a paid plan.

### Services fail with `failed calling webhook "mservice.elbv2.k8s.aws"` / `x509: certificate signed by unknown authority`
The Load Balancer Controller chart generates a new webhook certificate on
every render. The Argo CD Application ignores those fields
(`ignoreDifferences` + `RespectIgnoreDifferences`), but if the pair ever gets
out of step, reset it once:
```bash
kubectl -n kube-system delete secret aws-load-balancer-tls
kubectl delete mutatingwebhookconfiguration,validatingwebhookconfiguration aws-load-balancer-webhook
# let Argo CD recreate both from one render, then reload the controller:
kubectl -n kube-system rollout restart deploy/aws-load-balancer-controller
```
