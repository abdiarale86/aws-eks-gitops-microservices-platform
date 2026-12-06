output "vpc_id" {
  description = "ID of the development VPC."
  value       = module.vpc.vpc_id
}

output "vpc_cidr_block" {
  description = "CIDR block assigned to the development VPC."
  value       = module.vpc.vpc_cidr_block
}

output "availability_zones" {
  description = "Availability Zones used by the development VPC."
  value       = module.vpc.availability_zones
}

output "public_subnet_ids" {
  description = "IDs of the development public subnets."
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs of the development private subnets."
  value       = module.vpc.private_subnet_ids
}

output "nat_gateway_public_ips" {
  description = "Public IP addresses assigned to development NAT gateways."
  value       = module.vpc.nat_gateway_public_ips
}

output "cluster_name" {
  description = "Name of the development EKS cluster."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "Kubernetes API endpoint."
  value       = module.eks.cluster_endpoint
}

output "configure_kubectl" {
  description = "Command that adds the cluster to your kubeconfig."
  value       = "aws eks update-kubeconfig --region ${var.aws_region} --name ${module.eks.cluster_name}"
}

output "ecr_registry" {
  description = "ECR registry host. Set as the ECR_REGISTRY repository variable in GitHub."
  value       = "${module.ecr.registry_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
}

output "ecr_repository_urls" {
  description = "ECR repository URL per service."
  value       = module.ecr.repository_urls
}

output "ci_image_publisher_role_arn" {
  description = "Set as the AWS_IMAGE_PUBLISHER_ROLE_ARN repository variable in GitHub."
  value       = module.iam.ci_image_publisher_role_arn
}
