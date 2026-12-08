output "load_balancer_controller_role_arn" {
  description = "IAM role used by the AWS Load Balancer Controller."
  value       = aws_iam_role.load_balancer_controller.arn
}

output "ebs_csi_driver_role_arn" {
  description = "IAM role used by the Amazon EBS CSI driver."
  value       = aws_iam_role.ebs_csi.arn
}

output "kyverno_role_arn" {
  description = "IAM role Kyverno uses to read image signatures from ECR."
  value       = aws_iam_role.kyverno.arn
}
