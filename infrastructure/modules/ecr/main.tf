locals {
  common_tags = merge(
    var.tags,
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  )
}

resource "aws_ecr_repository" "this" { # nosemgrep: aws-ecr-mutable-image-tags -- IMMUTABLE_WITH_EXCLUSION is immutable; only cosign sha256-* tags are excluded
  #checkov:skip=CKV_AWS_51:False positive. Tags are immutable (IMMUTABLE_WITH_EXCLUSION); only cosign's sha256-* signature tags are excluded.
  #checkov:skip=CKV_AWS_136:AES256 (AWS owned key) is sufficient for public application images; a customer managed key adds cost without changing who can read them.
  for_each = var.repository_names

  name         = "${var.repository_prefix}/${each.key}"
  force_delete = var.force_delete

  # Release tags (git SHAs) can never be overwritten, so a tag always means
  # the same image. The exception is cosign's sha256-<digest>.sig/.att tags:
  # signing and attaching an SBOM both update the same artifact tag, which a
  # fully immutable repository would reject.
  image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"

  image_tag_mutability_exclusion_filter {
    filter      = "sha256-*"
    filter_type = "WILDCARD"
  }

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = merge(
    local.common_tags,
    {
      Name = "${var.repository_prefix}/${each.key}"
    }
  )
}

resource "aws_ecr_lifecycle_policy" "this" {
  for_each = aws_ecr_repository.this

  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images after ${var.untagged_image_expiry_days} days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.untagged_image_expiry_days
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the ${var.max_tagged_images} most recent tagged images"
        selection = {
          tagStatus      = "tagged"
          tagPatternList = ["*"]
          countType      = "imageCountMoreThan"
          countNumber    = var.max_tagged_images
        }
        action = { type = "expire" }
      }
    ]
  })
}
