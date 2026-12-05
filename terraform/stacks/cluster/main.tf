# Stack 1 of 2: network, EKS cluster and database. Apply this first.
#   terraform init -backend-config=envs/staging.backend.hcl
#   terraform apply -var-file=envs/staging.tfvars

locals {
  name    = "${var.name}-${var.environment}"
  is_prod = var.environment_tier == "prod"
}

module "network" {
  source = "../../modules/network"

  name                     = local.name
  cluster_name             = local.name
  cidr_block               = var.vpc_cidr
  az_count                 = 3
  single_nat_gateway       = !local.is_prod
  flow_logs_retention_days = 30
}

module "eks" {
  source = "../../modules/eks"

  name                       = local.name
  kubernetes_version         = var.kubernetes_version
  subnet_ids                 = module.network.private_subnet_ids
  public_access_cidrs        = var.api_access_cidrs
  admin_principal_arns       = var.admin_principal_arns
  viewer_principal_arns      = var.viewer_principal_arns
  system_node_instance_types = var.system_node_instance_types
}

module "database" {
  source = "../../modules/rds"

  name                       = local.name
  environment_tier           = var.environment_tier
  vpc_id                     = module.network.vpc_id
  subnet_ids                 = module.network.private_subnet_ids
  allowed_security_group_ids = [module.eks.cluster_security_group_id]
  instance_class             = var.database_instance_class
  reader_count               = local.is_prod ? 1 : 0
}
