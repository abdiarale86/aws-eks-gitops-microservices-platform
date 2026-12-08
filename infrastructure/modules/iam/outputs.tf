output "github_oidc_provider_arn" {
  description = "ARN of the GitHub Actions OIDC provider."
  value       = local.github_oidc_provider_arn
}

output "ci_image_publisher_role_arn" {
  description = "Role ARN to set as the AWS_IMAGE_PUBLISHER_ROLE_ARN repository variable in GitHub."
  value       = aws_iam_role.ci_image_publisher.arn
}
