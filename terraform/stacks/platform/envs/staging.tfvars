cluster_name     = "acme-staging"
environment      = "staging"
environment_tier = "nonprod"
region           = "eu-west-1"

domains = {
  public   = "staging.example.com"
  internal = "staging.internal.example.com"
}
certificate_arn        = "arn:aws:acm:eu-west-1:111122223333:certificate/00000000-0000-0000-0000-000000000000"
internal_ingress_cidrs = ["10.100.0.0/16"] # VPN client range

gitops = {
  repo_url          = "https://github.com/acme/eks-gitops-platform.git"
  github_app_secret = "argocd-github-app"
}
