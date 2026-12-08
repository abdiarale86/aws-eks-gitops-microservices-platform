locals {
  name_prefix = "${var.project_name}-${var.environment}"

  common_tags = merge(
    var.tags,
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  )

  github_oidc_url = "token.actions.githubusercontent.com"

  github_oidc_provider_arn = (
    var.create_github_oidc_provider
    ? aws_iam_openid_connect_provider.github[0].arn
    : data.aws_iam_openid_connect_provider.github[0].arn
  )
}

################################################################################
# GitHub Actions OIDC provider
#
# GitHub Actions exchanges a short-lived OIDC token for temporary AWS
# credentials. No access keys are stored in GitHub.
################################################################################

resource "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 1 : 0

  url            = "https://${local.github_oidc_url}"
  client_id_list = ["sts.amazonaws.com"]

  tags = local.common_tags
}

data "aws_iam_openid_connect_provider" "github" {
  count = var.create_github_oidc_provider ? 0 : 1

  url = "https://${local.github_oidc_url}"
}

################################################################################
# CI image publisher role
#
# Trust is limited to one repository AND one branch, so a workflow on a fork,
# a feature branch or a pull request cannot push to the registry.
################################################################################

data "aws_iam_policy_document" "ci_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_url}:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.github_oidc_url}:sub"
      values   = ["repo:${var.github_repository}:ref:refs/heads/${var.github_branch}"]
    }
  }
}

resource "aws_iam_role" "ci_image_publisher" {
  name                 = "${local.name_prefix}-github-image-publisher"
  description          = "Assumed by GitHub Actions on ${var.github_repository}@${var.github_branch} to push, sign and attest images in ECR."
  assume_role_policy   = data.aws_iam_policy_document.ci_assume_role.json
  max_session_duration = 3600

  tags = merge(
    local.common_tags,
    {
      Name = "${local.name_prefix}-github-image-publisher"
    }
  )
}

data "aws_iam_policy_document" "ci_image_publisher" {
  # GetAuthorizationToken cannot be scoped to a repository.
  statement {
    sid       = "EcrLogin"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "PushPullProjectRepositories"
    effect = "Allow"

    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:CompleteLayerUpload",
      "ecr:DescribeImages",
      "ecr:DescribeImageScanFindings",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:ListImages",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
    ]

    resources = var.ecr_repository_arns
  }
}

resource "aws_iam_role_policy" "ci_image_publisher" {
  name   = "ecr-publish"
  role   = aws_iam_role.ci_image_publisher.id
  policy = data.aws_iam_policy_document.ci_image_publisher.json
}
