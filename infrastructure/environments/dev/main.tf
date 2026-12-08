locals {
  # One repository per application service, plus "redis", which CI mirrors
  # from Docker Hub so every image the cluster runs comes from our registry
  # and is signed by our pipeline.
  ecr_repositories = toset(concat(var.application_services, ["redis"]))
}

module "vpc" {
  source = "../../modules/vpc"

  project_name       = var.project_name
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  az_count           = var.az_count
  enable_nat_gateway = var.enable_nat_gateway
  single_nat_gateway = var.single_nat_gateway
  cluster_name       = var.cluster_name
  tags               = var.tags
}

module "eks" {
  source = "../../modules/eks"

  project_name       = var.project_name
  environment        = var.environment
  cluster_name       = var.cluster_name
  kubernetes_version = var.kubernetes_version
  private_subnet_ids = module.vpc.private_subnet_ids

  endpoint_public_access  = var.endpoint_public_access
  endpoint_private_access = true
  public_access_cidrs     = var.public_access_cidrs

  node_instance_types = var.node_instance_types
  node_capacity_type  = var.node_capacity_type
  node_min_size       = var.node_min_size
  node_desired_size   = var.node_desired_size
  node_max_size       = var.node_max_size

  admin_principal_arn = var.admin_principal_arn
  tags                = var.tags
}

module "ecr" {
  source = "../../modules/ecr"

  project_name     = var.project_name
  environment      = var.environment
  repository_names = local.ecr_repositories
  force_delete     = true # dev only: lets `terraform destroy` clean up fully
  tags             = var.tags
}

module "iam" {
  source = "../../modules/iam"

  project_name                = var.project_name
  environment                 = var.environment
  github_repository           = var.github_repository
  create_github_oidc_provider = var.create_github_oidc_provider
  ecr_repository_arns         = module.ecr.repository_arns
  tags                        = var.tags
}

module "eks_addons" {
  source = "../../modules/eks-addons"

  project_name        = var.project_name
  environment         = var.environment
  cluster_name        = module.eks.cluster_name
  kubernetes_version  = module.eks.kubernetes_version
  ecr_repository_arns = module.ecr.repository_arns
  tags                = var.tags
}
