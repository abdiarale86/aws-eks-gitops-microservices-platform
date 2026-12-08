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

variable "github_repository" {
  description = "GitHub repository allowed to assume the CI role, in owner/name form."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "github_repository must be in owner/name form."
  }
}

variable "github_branch" {
  description = "Only workflows running on this branch can push images."
  type        = string
  default     = "main"
}

variable "create_github_oidc_provider" {
  description = "Whether to create the GitHub Actions OIDC provider. An AWS account can only have one per URL, so set false if it already exists."
  type        = bool
  default     = true
}

variable "ecr_repository_arns" {
  description = "ECR repositories the CI role may push to."
  type        = list(string)
}

variable "tags" {
  description = "Additional tags applied to IAM resources."
  type        = map(string)
  default     = {}
}
