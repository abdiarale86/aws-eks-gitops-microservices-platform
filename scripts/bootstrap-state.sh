#!/usr/bin/env bash
# Creates the Terraform state bucket in the current AWS account, then moves
# the bootstrap configuration's own state into that bucket.
#
# Chicken-and-egg: the bucket that stores state must exist before any
# configuration can use it, so the first apply runs with local state.
#
# Usage: scripts/bootstrap-state.sh
set -euo pipefail

cd "$(dirname "$0")/../infrastructure/bootstrap/terraform-state"

account_id=$(aws sts get-caller-identity --query Account --output text)
expected_bucket="abdi-eks-gitops-tfstate-${account_id}-ca-central-1"

if ! grep -q "$expected_bucket" versions.tf; then
  echo "versions.tf points at a different bucket than this account would create:" >&2
  grep 'bucket' versions.tf >&2
  echo "Expected: $expected_bucket. Update the backend blocks first." >&2
  exit 1
fi

if aws s3api head-bucket --bucket "$expected_bucket" --region ca-central-1 2>/dev/null; then
  echo "State bucket $expected_bucket already exists. Nothing to bootstrap."
  terraform init -reconfigure -input=false
  exit 0
fi

# Local state left over from another account would make Terraform try to
# manage that account's bucket. Keep it as a backup, out of the way.
if ls terraform.tfstate* >/dev/null 2>&1; then
  backup_dir=".state-backup-$(date +%Y%m%d%H%M%S)"
  mkdir -p "$backup_dir"
  mv terraform.tfstate* "$backup_dir"/
  echo "Moved existing local state to $backup_dir/"
fi

echo "1/3 Creating $expected_bucket with local state..."
cat > backend_override.tf <<'HCL'
terraform {
  backend "local" {}
}
HCL
trap 'rm -f backend_override.tf' EXIT

terraform init -reconfigure -input=false
terraform apply -input=false

echo "2/3 Migrating bootstrap state into the bucket..."
rm -f backend_override.tf
terraform init -migrate-state -force-copy -input=false

echo "3/3 Done. State bucket: $expected_bucket"
rm -f terraform.tfstate terraform.tfstate.backup
