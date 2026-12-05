cluster_name     = "acme-prod"
environment      = "prod"
environment_tier = "prod"
region           = "eu-west-1"

domains = {
  public   = "example.com"
  internal = "internal.example.com"
}
certificate_arn        = "arn:aws:acm:eu-west-1:111122223333:certificate/00000000-0000-0000-0000-000000000000"
internal_ingress_cidrs = ["10.100.0.0/16"]

# Behind Cloudflare: accept only Cloudflare's ranges (https://www.cloudflare.com/ips-v4) so
# nobody can skip its WAF by calling the ALB directly. Shortened here; list them all.
public_ingress_cidrs = ["173.245.48.0/20", "103.21.244.0/22", "103.22.200.0/22", "104.16.0.0/13"]

karpenter = {
  ami_alias = "al2023@v20261120"
  cpu_limit = 256
}

gitops = {
  repo_url          = "https://github.com/acme/eks-gitops-platform.git"
  github_app_secret = "argocd-github-app"
}

api_gateway = {
  routes = {
    orders = { host = "orders.internal.example.com", require_jwt = true }
    status = { host = "status.internal.example.com" }
  }
  jwt = {
    issuer   = "https://login.example.com/"
    audience = ["https://api.example.com"]
  }
  allowed_origins = ["https://example.com"]
}
