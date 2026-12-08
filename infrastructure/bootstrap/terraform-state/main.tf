data "aws_caller_identity" "current" {}

locals {
  aws_region = "ca-central-1"

  project_name = "aws-eks-gitops-microservices-platform"

  state_bucket_name = "abdi-eks-gitops-tfstate-${data.aws_caller_identity.current.account_id}-${local.aws_region}"

  common_tags = {
    Project     = local.project_name
    Environment = "shared"
    Owner       = "Abdi"
    ManagedBy   = "Terraform"
    Purpose     = "TerraformRemoteState"
  }
}

provider "aws" {
  region = local.aws_region

  default_tags {
    tags = local.common_tags
  }
}

resource "aws_s3_bucket" "terraform_state" {
  #checkov:skip=CKV2_AWS_61:Every state version is kept on purpose so any past state can be restored.
  #checkov:skip=CKV2_AWS_62:No consumers need state-change events.
  #checkov:skip=CKV_AWS_144:Single-region project; versioning covers accidental deletion and corruption.
  #checkov:skip=CKV_AWS_145:AES256 server-side encryption plus an HTTPS-only policy; see ADR 0001.
  #checkov:skip=CKV_AWS_18:Access logging would need a second bucket; CloudTrail records state access.
  bucket = local.state_bucket_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

data "aws_iam_policy_document" "require_secure_transport" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    resources = [
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*"
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "require_secure_transport" {
  bucket = aws_s3_bucket.terraform_state.id
  policy = data.aws_iam_policy_document.require_secure_transport.json

  depends_on = [
    aws_s3_bucket_public_access_block.terraform_state
  ]
}
