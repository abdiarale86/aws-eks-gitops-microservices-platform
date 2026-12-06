variable "project_name" {
  description = "Name of the project. Used for tagging ECR repositories."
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

variable "repository_prefix" {
  description = "Prefix for every repository name, for example online-boutique gives online-boutique/frontend."
  type        = string
  default     = "online-boutique"
}

variable "repository_names" {
  description = "Repository names to create under repository_prefix: one per application service, plus mirrored third-party images."
  type        = set(string)

  validation {
    condition     = length(var.repository_names) > 0
    error_message = "repository_names must contain at least one repository."
  }
}

variable "max_tagged_images" {
  description = "Number of tagged artifacts to keep per repository. Each release uses three tags (image, cosign signature, SBOM attestation), so 90 keeps about 30 releases."
  type        = number
  default     = 90
}

variable "untagged_image_expiry_days" {
  description = "Days after which untagged images (superseded builds) are expired."
  type        = number
  default     = 7
}

variable "force_delete" {
  description = "Whether repositories can be destroyed while they still contain images. Keep false outside short-lived test environments."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Additional tags applied to ECR repositories."
  type        = map(string)
  default     = {}
}
