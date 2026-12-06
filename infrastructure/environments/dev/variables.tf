variable "aws_region" {
  description = "AWS Region where development infrastructure will be deployed."
  type        = string
  default     = "ca-central-1"
}

variable "project_name" {
  description = "Name used when naming and tagging project resources."
  type        = string
}

variable "environment" {
  description = "Deployment environment."
  type        = string

  validation {
    condition     = var.environment == "dev"
    error_message = "The development root configuration requires environment to be dev."
  }
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block assigned to the development VPC."
  type        = string
}

variable "az_count" {
  description = "Number of Availability Zones used by the development VPC."
  type        = number
}

variable "enable_nat_gateway" {
  description = "Whether NAT gateways are enabled."
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "Whether private subnets share one NAT gateway."
  type        = bool
  default     = true
}

variable "cluster_name" {
  description = "Name of the development EKS cluster."
  type        = string
}

variable "tags" {
  description = "Additional tags applied to development resources."
  type        = map(string)
  default     = {}
}

variable "kubernetes_version" {
  description = "Kubernetes version for the development EKS cluster."
  type        = string
}

variable "endpoint_public_access" {
  description = "Whether the Kubernetes API endpoint is reachable from the internet (restricted to public_access_cidrs)."
  type        = bool
  default     = true
}

variable "public_access_cidrs" {
  description = "CIDR blocks allowed to reach the public Kubernetes API endpoint, for example your own IP as x.x.x.x/32."
  type        = list(string)
}

variable "node_instance_types" {
  description = "EC2 instance types for the managed node group."
  type        = list(string)
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT."
  type        = string
  default     = "ON_DEMAND"
}

variable "node_min_size" {
  description = "Minimum number of worker nodes."
  type        = number
}

variable "node_desired_size" {
  description = "Desired number of worker nodes."
  type        = number
}

variable "node_max_size" {
  description = "Maximum number of worker nodes."
  type        = number
}

variable "admin_principal_arn" {
  description = "IAM role or user ARN that receives cluster-admin access through an EKS access entry."
  type        = string
}

variable "github_repository" {
  description = "GitHub repository (owner/name) whose main-branch workflows may push images to ECR."
  type        = string
}

variable "create_github_oidc_provider" {
  description = "Create the GitHub Actions OIDC provider. Set false if the AWS account already has one."
  type        = bool
  default     = true
}

variable "application_services" {
  description = "Online Boutique services built by CI. One ECR repository is created per service."
  type        = list(string)
}
