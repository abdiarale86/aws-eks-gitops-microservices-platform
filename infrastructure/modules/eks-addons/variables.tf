variable "project_name" {
  description = "Name of the project. Used for naming and tagging IAM resources."
  type        = string
}

variable "environment" {
  description = "Deployment environment. Supported values are dev and prod."
  type        = string

  validation {
    condition     = contains(["dev", "prod"], var.environment)
    error_message = "environment must be either dev or prod."
  }
}

variable "cluster_name" {
  description = "Name of the EKS cluster the add-ons run in. Also prefixes the IAM role names, so keep it short."
  type        = string

  validation {
    condition     = length(var.cluster_name) <= 30
    error_message = "cluster_name must be 30 characters or fewer so derived IAM role names stay within AWS's 64-character limit."
  }
}

variable "kubernetes_version" {
  description = "Kubernetes version of the cluster. Used to pick a compatible EBS CSI driver add-on version."
  type        = string
}

variable "ecr_repository_arns" {
  description = "ECR repositories Kyverno may read signatures and attestations from."
  type        = list(string)
}

variable "tags" {
  description = "Additional tags applied to add-on resources."
  type        = map(string)
  default     = {}
}
