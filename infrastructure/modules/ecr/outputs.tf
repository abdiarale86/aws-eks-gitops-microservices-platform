output "repository_urls" {
  description = "Map of repository name to repository URL."
  value       = { for name, repo in aws_ecr_repository.this : name => repo.repository_url }
}

output "repository_arns" {
  description = "ARNs of every repository created by the module."
  value       = [for repo in aws_ecr_repository.this : repo.arn]
}

output "registry_id" {
  description = "AWS account ID that owns the registry."
  value       = one(distinct([for repo in aws_ecr_repository.this : repo.registry_id]))
}
