# Stack 2 of 2: everything that runs inside the cluster, plus the optional API Gateway.
#   terraform init -backend-config=envs/staging.backend.hcl
#   terraform apply -var-file=envs/staging.tfvars

module "addons" {
  source = "../../modules/eks-addons"

  cluster_name           = var.cluster_name
  environment            = var.environment
  environment_tier       = var.environment_tier
  vpc_id                 = data.aws_eks_cluster.this.vpc_config[0].vpc_id
  domains                = var.domains
  certificate_arn        = var.certificate_arn
  public_ingress_cidrs   = var.public_ingress_cidrs
  internal_ingress_cidrs = var.internal_ingress_cidrs
  addons                 = var.addons
  karpenter              = var.karpenter
  gitops                 = var.gitops
}

# API Gateway needs the internal ALB, which the load balancer controller creates a
# minute after the first apply. Set var.api_gateway and apply again.
data "aws_lb" "internal" {
  count = var.api_gateway == null ? 0 : 1
  name  = module.addons.load_balancer_names["internal"]
}

data "aws_lb_listener" "internal_http" {
  count             = var.api_gateway == null ? 0 : 1
  load_balancer_arn = data.aws_lb.internal[0].arn
  port              = 80
}

module "api_gateway" {
  source = "../../modules/api-gateway"
  count  = var.api_gateway == null ? 0 : 1

  name                           = "${var.cluster_name}-api"
  vpc_id                         = data.aws_eks_cluster.this.vpc_config[0].vpc_id
  subnet_ids                     = data.aws_eks_cluster.this.vpc_config[0].subnet_ids
  internal_alb_listener_arn      = data.aws_lb_listener.internal_http[0].arn
  internal_alb_security_group_id = module.addons.alb_security_group_ids["internal"]
  routes                         = var.api_gateway.routes
  jwt                            = var.api_gateway.jwt
  allowed_origins                = var.api_gateway.allowed_origins
}
