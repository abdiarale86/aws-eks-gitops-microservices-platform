data "aws_partition" "current" {}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

################################################################################
# Secrets encryption
#
# Kubernetes Secrets are envelope-encrypted with a customer managed KMS key, so
# a copy of etcd on its own is not enough to read them.
################################################################################

data "aws_iam_policy_document" "kms" {
  #checkov:skip=CKV_AWS_109:In a key policy "*" means this key only. Standard root-account delegation.
  #checkov:skip=CKV_AWS_111:In a key policy "*" means this key only.
  #checkov:skip=CKV_AWS_356:In a key policy "*" means this key only.
  # Account administrators manage the key through IAM policies.
  statement {
    sid       = "AccountAdministration"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:${data.aws_partition.current.partition}:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }

  # CloudWatch Logs encrypts the control-plane log group with the same key,
  # limited to this cluster's log group.
  statement {
    sid    = "CloudWatchLogsEncryption"
    effect = "Allow"

    actions = [
      "kms:Decrypt*",
      "kms:Describe*",
      "kms:Encrypt*",
      "kms:GenerateDataKey*",
      "kms:ReEncrypt*",
    ]

    resources = ["*"]

    principals {
      type        = "Service"
      identifiers = ["logs.${data.aws_region.current.region}.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "kms:EncryptionContext:aws:logs:arn"
      values   = ["arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:log-group:/aws/eks/${var.cluster_name}/cluster"]
    }
  }
}

resource "aws_kms_key" "cluster" {
  description             = "Envelope encryption for Kubernetes Secrets and control-plane logs in ${var.cluster_name}"
  enable_key_rotation     = true
  deletion_window_in_days = var.kms_deletion_window_in_days
  policy                  = data.aws_iam_policy_document.kms.json

  tags = merge(
    local.common_tags,
    {
      Name = "${local.name_prefix}-eks-secrets"
    }
  )
}

resource "aws_kms_alias" "cluster" {
  name          = "alias/${var.cluster_name}-secrets"
  target_key_id = aws_kms_key.cluster.key_id
}

################################################################################
# Control plane logs
#
# Created before the cluster so Terraform owns the retention period instead of
# EKS creating a log group that never expires.
################################################################################

resource "aws_cloudwatch_log_group" "cluster" {
  #checkov:skip=CKV_AWS_338:Retention is a per-environment cost decision (var.log_retention_in_days); dev keeps 30 days.
  name              = "/aws/eks/${var.cluster_name}/cluster"
  retention_in_days = var.log_retention_in_days
  kms_key_id        = aws_kms_key.cluster.arn

  tags = local.common_tags
}

################################################################################
# Cluster
################################################################################

resource "aws_eks_cluster" "this" {
  #checkov:skip=CKV_AWS_38:public_access_cidrs is required, and the preconditions below reject an empty list and 0.0.0.0/0. Checkov cannot see tfvars in CI.
  #checkov:skip=CKV_AWS_39:The public endpoint is restricted to public_access_cidrs (enforced by preconditions below). A private-only endpoint would need a VPN or bastion.
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  enabled_cluster_log_types = var.control_plane_log_types

  # Access entries only: no aws-auth ConfigMap, and the identity that ran
  # Terraform does not get hidden admin rights. Admin access is granted
  # explicitly below.
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }

  vpc_config {
    subnet_ids              = var.private_subnet_ids
    endpoint_private_access = var.endpoint_private_access
    endpoint_public_access  = var.endpoint_public_access
    public_access_cidrs     = var.endpoint_public_access ? var.public_access_cidrs : null
  }

  encryption_config {
    resources = ["secrets"]

    provider {
      key_arn = aws_kms_key.cluster.arn
    }
  }

  # Standard support only. Extended support costs six times as much per hour,
  # so an out-of-date cluster should fail loudly rather than quietly bill.
  upgrade_policy {
    support_type = "STANDARD"
  }

  tags = merge(
    local.common_tags,
    {
      Name = var.cluster_name
    }
  )

  lifecycle {
    precondition {
      condition     = !var.endpoint_public_access || length(var.public_access_cidrs) > 0
      error_message = "public_access_cidrs must list at least one CIDR when endpoint_public_access is true. An empty list would open the API endpoint to 0.0.0.0/0."
    }

    precondition {
      condition     = !contains(var.public_access_cidrs, "0.0.0.0/0")
      error_message = "public_access_cidrs must not contain 0.0.0.0/0. Restrict the public API endpoint to known addresses."
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.cluster_policy,
    aws_iam_role_policy.cluster_encryption,
    aws_cloudwatch_log_group.cluster,
  ]
}

################################################################################
# Administrator access
################################################################################

resource "aws_eks_access_entry" "admin" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = var.admin_principal_arn
  type          = "STANDARD"

  tags = local.common_tags
}

resource "aws_eks_access_policy_association" "admin" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_eks_access_entry.admin.principal_arn
  policy_arn    = "arn:${data.aws_partition.current.partition}:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }
}

################################################################################
# Worker nodes
#
# A launch template is used so the nodes get:
# - IMDSv2 only, with a hop limit of 1. Pods cannot reach the instance
#   metadata service, so they cannot borrow the node role. Workloads get
#   their own AWS permissions through EKS Pod Identity instead.
# - Encrypted gp3 root volumes.
################################################################################

resource "aws_launch_template" "node" {
  name_prefix = "${local.name_prefix}-eks-node-"
  description = "Launch template for ${var.cluster_name} managed nodes"

  update_default_version = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = var.node_disk_size
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  monitoring {
    enabled = true
  }

  tag_specifications {
    resource_type = "instance"

    tags = merge(
      local.common_tags,
      {
        Name = "${local.name_prefix}-eks-node"
      }
    )
  }

  tag_specifications {
    resource_type = "volume"

    tags = local.common_tags
  }

  tags = local.common_tags
}

resource "aws_eks_node_group" "this" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${local.name_prefix}-default"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.private_subnet_ids

  instance_types = var.node_instance_types
  capacity_type  = var.node_capacity_type
  ami_type       = var.node_ami_type

  scaling_config {
    min_size     = var.node_min_size
    desired_size = var.node_desired_size
    max_size     = var.node_max_size
  }

  update_config {
    max_unavailable = 1
  }

  launch_template {
    id      = aws_launch_template.node.id
    version = aws_launch_template.node.latest_version
  }

  labels = {
    "node.kubernetes.io/pool" = "default"
  }

  tags = merge(
    local.common_tags,
    {
      Name = "${local.name_prefix}-default"
    }
  )

  lifecycle {
    # The cluster autoscaler or an operator may change the desired size.
    # Terraform should not scale the group back on every apply.
    ignore_changes = [scaling_config[0].desired_size]

    precondition {
      condition     = var.node_min_size <= var.node_desired_size && var.node_desired_size <= var.node_max_size
      error_message = "Node group sizes must satisfy node_min_size <= node_desired_size <= node_max_size."
    }
  }

  depends_on = [
    aws_iam_role_policy_attachment.node_worker_policy,
    aws_iam_role_policy_attachment.node_ecr_policy,
    aws_iam_role_policy_attachment.node_cni_policy,
  ]
}

################################################################################
# Core add-ons
#
# Managed by EKS so security patches arrive through the add-on API rather than
# hand-edited manifests. The latest version compatible with the cluster's
# Kubernetes version is resolved at plan time.
################################################################################

locals {
  # Add-ons that must exist before nodes can join and become Ready.
  pre_node_addons = toset(["vpc-cni", "kube-proxy", "eks-pod-identity-agent"])

  # Add-ons that schedule pods, so they need nodes first.
  post_node_addons = toset(["coredns"])
}

data "aws_eks_addon_version" "this" {
  for_each = setunion(local.pre_node_addons, local.post_node_addons)

  addon_name         = each.key
  kubernetes_version = aws_eks_cluster.this.version
  most_recent        = true
}

resource "aws_eks_addon" "pre_node" {
  for_each = local.pre_node_addons

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = data.aws_eks_addon_version.this[each.key].version
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  # The VPC CNI only enforces Kubernetes NetworkPolicies when this is on.
  configuration_values = each.key == "vpc-cni" ? jsonencode({
    enableNetworkPolicy = "true"
  }) : null

  tags = local.common_tags
}

resource "aws_eks_addon" "post_node" {
  for_each = local.post_node_addons

  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = each.key
  addon_version               = data.aws_eks_addon_version.this[each.key].version
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  tags = local.common_tags

  depends_on = [aws_eks_node_group.this]
}
