locals {
  # IAM role names are limited to 64 characters, so these roles are named
  # after the (short) cluster name rather than the full project name.
  role_prefix = var.cluster_name

  common_tags = merge(
    var.tags,
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  )
}

################################################################################
# EKS Pod Identity
#
# Each controller gets its own IAM role, bound to exactly one Kubernetes
# service account. Pods cannot reach the node's instance metadata (hop limit 1),
# so this is the only way a workload gets AWS permissions.
################################################################################

data "aws_iam_policy_document" "pod_identity_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

################################################################################
# AWS Load Balancer Controller
#
# Policy is the upstream iam_policy.json for the pinned controller version
# (v3.6.3). Update the file together with the Helm chart version.
################################################################################

resource "aws_iam_role" "load_balancer_controller" {
  name               = "${local.role_prefix}-aws-load-balancer-controller"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json

  tags = local.common_tags
}

resource "aws_iam_role_policy" "load_balancer_controller" {
  name   = "aws-load-balancer-controller"
  role   = aws_iam_role.load_balancer_controller.id
  policy = file("${path.module}/policies/aws-load-balancer-controller.json")
}

resource "aws_eks_pod_identity_association" "load_balancer_controller" {
  cluster_name    = var.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.load_balancer_controller.arn

  tags = local.common_tags
}

################################################################################
# Amazon EBS CSI driver
#
# Needed for persistent volumes (Prometheus and Grafana storage).
################################################################################

resource "aws_iam_role" "ebs_csi" {
  name               = "${local.role_prefix}-ebs-csi-driver"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json

  tags = local.common_tags
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.ebs_csi.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

data "aws_eks_addon_version" "ebs_csi" {
  addon_name         = "aws-ebs-csi-driver"
  kubernetes_version = var.kubernetes_version
  most_recent        = true
}

resource "aws_eks_addon" "ebs_csi" {
  cluster_name                = var.cluster_name
  addon_name                  = "aws-ebs-csi-driver"
  addon_version               = data.aws_eks_addon_version.ebs_csi.version
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  pod_identity_association {
    role_arn        = aws_iam_role.ebs_csi.arn
    service_account = "ebs-csi-controller-sa"
  }

  tags = local.common_tags

  depends_on = [aws_iam_role_policy_attachment.ebs_csi]
}

################################################################################
# Kyverno
#
# The admission controller reads image signatures and SBOM attestations from
# ECR to decide whether a pod may run. Read-only, project repositories only.
################################################################################

resource "aws_iam_role" "kyverno" {
  name               = "${local.role_prefix}-kyverno-image-verification"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_trust.json

  tags = local.common_tags
}

data "aws_iam_policy_document" "kyverno" {
  statement {
    sid       = "EcrLogin"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid    = "ReadSignaturesAndAttestations"
    effect = "Allow"

    actions = [
      "ecr:BatchGetImage",
      "ecr:DescribeImages",
      "ecr:GetDownloadUrlForLayer",
      "ecr:ListImages",
    ]

    resources = var.ecr_repository_arns
  }
}

resource "aws_iam_role_policy" "kyverno" {
  name   = "ecr-read-signatures"
  role   = aws_iam_role.kyverno.id
  policy = data.aws_iam_policy_document.kyverno.json
}

resource "aws_eks_pod_identity_association" "kyverno" {
  cluster_name    = var.cluster_name
  namespace       = "kyverno"
  service_account = "kyverno-admission-controller"
  role_arn        = aws_iam_role.kyverno.arn

  tags = local.common_tags
}
