# Architecture

## AWS (Terraform)

```mermaid
flowchart TB
  user([Shopper]) --> alb

  subgraph vpc["VPC 10.10.0.0/16 · ca-central-1 · 2 AZs"]
    subgraph public["Public subnets"]
      alb["Application Load Balancer<br/>(AWS Load Balancer Controller)"]
      nat["NAT gateway"]
    end
    subgraph private["Private subnets"]
      subgraph eks["EKS cluster gitops-dev-eks"]
        nodes["Managed node group<br/>3 × m7i-flex.large · IMDSv2 hop limit 1 · encrypted gp3"]
      end
    end
  end

  alb --> nodes
  nodes --> nat
  nodes -. pull signed images .-> ecr[("ECR<br/>online-boutique/*")]
  kms["KMS key<br/>Secrets + control-plane logs"] --- eks
  gha["GitHub Actions"] -- OIDC, main branch only --> role["image-publisher role"] --> ecr
```

| Module | What it creates |
| --- | --- |
| `bootstrap/terraform-state` | Versioned, encrypted, HTTPS-only S3 bucket for state (ADR 0001) |
| `modules/vpc` | VPC, public and private subnets per AZ, NAT, default-deny default security group, REJECT flow logs |
| `modules/eks` | Cluster (access entries, KMS Secrets encryption, all control-plane logs), launch template, managed node group, core add-ons with NetworkPolicy enforcement |
| `modules/ecr` | One repository per service plus `redis`; immutable tags except cosign artifacts (ADR 0005), scan on push, lifecycle rules |
| `modules/iam` | GitHub Actions OIDC provider and an image-publisher role trusted only for this repository's `main` |
| `modules/eks-addons` | EKS Pod Identity roles for the Load Balancer Controller, EBS CSI driver and Kyverno (ADR 0002) |

## Kubernetes (Argo CD)

Argo CD is installed once by `scripts/bootstrap-argocd.sh`; everything else
comes from `gitops/applications/dev` (ADR 0006).

| Sync wave | Application | Purpose |
| --- | --- | --- |
| -5 | `platform-storage` | Default encrypted gp3 StorageClass |
| -4 | `platform-observability` | kube-prometheus-stack (Prometheus, Alertmanager, Grafana) + custom alerts |
| -4 | `platform-metrics-server` | CPU metrics for the frontend HPA |
| -4 | `platform-aws-load-balancer-controller` | Creates the ALB from the app's Ingress |
| -3 | `platform-kyverno` | Admission controller |
| -2 | `platform-policies` | Signature/SBOM verification, registry, hardening and resource policies |
| 0 | `online-boutique` | The application |

## Application

Online Boutique is 11 gRPC microservices plus Redis. The Helm chart
(`helm/online-boutique`) runs every container as non-root with a read-only
root filesystem and all capabilities dropped, pins images by digest, and puts
a default-deny NetworkPolicy in front of every service, admitting only its
real callers:

```mermaid
flowchart LR
  alb[ALB] --> frontend
  loadgenerator --> frontend
  frontend --> ad[adservice] & cart[cartservice] & catalog[productcatalogservice] & currency[currencyservice] & rec[recommendationservice] & ship[shippingservice] & checkout[checkoutservice]
  checkout --> catalog & ship & payment[paymentservice] & email[emailservice] & currency & cart
  rec --> catalog
  cart --> redis[(redis-cart)]
```
