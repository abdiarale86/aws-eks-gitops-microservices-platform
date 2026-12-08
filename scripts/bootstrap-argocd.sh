#!/usr/bin/env bash
# One-time install of Argo CD on the dev cluster, then hand over to GitOps:
# the root Application makes Argo CD install everything else from Git.
#
# Usage: scripts/bootstrap-argocd.sh
set -euo pipefail

ARGOCD_CHART_VERSION="10.18.2"
root="$(cd "$(dirname "$0")/.." && pwd)"

context=$(kubectl config current-context)
echo "Installing Argo CD into: $context"

helm repo add argo https://argoproj.github.io/argo-helm >/dev/null 2>&1 || true
helm repo update argo >/dev/null

helm upgrade --install argo-cd argo/argo-cd \
  --version "$ARGOCD_CHART_VERSION" \
  --namespace argocd --create-namespace \
  --values "$root/gitops/bootstrap/argocd-values.yaml" \
  --wait --timeout 10m

kubectl apply -f "$root/gitops/bootstrap/root-dev.yaml"

cat <<MSG

Argo CD is installed and now syncing gitops/applications/dev.

Watch progress:
  kubectl -n argocd get applications -w

Open the UI:
  kubectl -n argocd port-forward svc/argo-cd-argocd-server 8080:80
  # user: admin, password:
  kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
MSG
