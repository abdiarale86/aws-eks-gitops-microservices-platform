# CI/CD

## Workflows

| Workflow | Trigger | Needs AWS? | What it does |
| --- | --- | --- | --- |
| `ci.yml` | Every PR and push to `main` | No | Terraform fmt/validate, tflint, checkov · gitleaks over full history · Semgrep (Terraform, Kubernetes, Actions, Dockerfile rules) · Helm lint + kubeconform (incl. CRDs) · Kyverno policy tests · actionlint + shellcheck |
| `build.yml` | Push to `main` touching `src/**`, or manual | Yes (OIDC) | For each changed service: build → Trivy → push → SBOM → sign → attest → verify → commit digest |
| `mirror.yml` | Change to `.github/mirror-images.txt`, or manual | Yes (OIDC) | Copy pinned third-party images into ECR, scan, sign, commit digest |

## From commit to running pod

```mermaid
sequenceDiagram
  autonumber
  participant Dev as Developer
  participant GH as GitHub Actions
  participant ECR
  participant Sig as Sigstore (Fulcio + Rekor)
  participant Git as values-dev.yaml
  participant Argo as Argo CD
  participant Ky as Kyverno
  Dev->>GH: merge to main (src/frontend changed)
  GH->>GH: docker build, Trivy (fail on fixable CRITICAL)
  GH->>ECR: push frontend:<git sha> (OIDC role, main only)
  GH->>GH: Syft → CycloneDX SBOM
  GH->>Sig: keyless certificate for build.yml@refs/heads/main
  GH->>ECR: signature + SBOM attestation
  GH->>GH: cosign verify (same rules as the cluster)
  GH->>Git: commit new digest [skip ci]
  Argo->>Git: detects change, syncs
  Argo->>Ky: create Deployment/Pod
  Ky->>ECR: fetch signature + attestation (Pod Identity, read-only)
  Ky-->>Argo: admitted (tag replaced by verified digest)
```

## Setup (once per AWS account)

After `terraform apply`, add these **repository variables** in GitHub
(Settings → Secrets and variables → Actions → Variables):

| Variable | Value |
| --- | --- |
| `AWS_IMAGE_PUBLISHER_ROLE_ARN` | `terraform output -raw ci_image_publisher_role_arn` |

No secrets are needed: AWS access uses OIDC, and signing is keyless.

The promote step pushes to `main` as `github-actions[bot]`. If `main` is
protected, allow GitHub Actions to bypass the rule for this commit, or switch
the promote step to open a pull request.

## Supply-chain hygiene in the workflows

- Every third-party action is pinned to a full commit SHA (tag in a comment).
- CLI tools (trivy, kyverno, kubeconform, actionlint) are downloaded from
  pinned releases and checked against the release's SHA-256 checksums
  (`scripts/ci/install-tool.sh`).
- Workflows default to `contents: read`; jobs request `id-token: write` or
  `contents: write` only where they need it.
