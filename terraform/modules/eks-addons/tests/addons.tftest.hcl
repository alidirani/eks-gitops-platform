mock_provider "aws" {
  source = "../../tests/mocks/aws"
}

mock_provider "helm" {}

mock_provider "kubernetes" {}

mock_provider "kubectl" {}

variables {
  cluster_name           = "acme-staging"
  environment            = "staging"
  environment_tier       = "nonprod"
  vpc_id                 = "vpc-123"
  domains                = { public = "staging.example.com", internal = "staging.internal.example.com" }
  certificate_arn        = "arn:aws:acm:eu-west-1:111122223333:certificate/00000000-0000-0000-0000-000000000000"
  internal_ingress_cidrs = ["10.100.0.0/16"]
  gitops                 = { repo_url = "https://github.com/acme/eks-gitops-platform.git", github_app_secret = "argocd-github-app" }
}

run "nonprod_nodes_may_use_spot" {
  command = apply

  assert {
    condition     = strcontains(kubectl_manifest.karpenter_node_pool[0].yaml_body, "[\"spot\",\"on-demand\"]")
    error_message = "Non-prod Karpenter nodes should prefer Spot."
  }

  assert {
    condition     = strcontains(kubectl_manifest.argocd_root_app[0].yaml_body, "gitops/apps/staging")
    error_message = "The root app must sync this environment's folder."
  }

  assert {
    condition     = output.secrets_prefix == "acme-staging/"
    error_message = "Secrets are read from the cluster's own prefix."
  }
}

run "prod_nodes_stay_on_demand" {
  command = apply

  variables {
    environment_tier = "prod"
  }

  assert {
    condition     = strcontains(kubectl_manifest.karpenter_node_pool[0].yaml_body, "[\"on-demand\"]") && !strcontains(kubectl_manifest.karpenter_node_pool[0].yaml_body, "spot")
    error_message = "Prod Karpenter nodes must be on-demand only."
  }
}

run "external_secrets_reads_only_this_clusters_secrets" {
  command = plan

  assert {
    condition     = one(one(data.aws_iam_policy_document.external_secrets.statement).resources) == "arn:aws:secretsmanager:eu-west-1:111122223333:secret:acme-staging/*"
    error_message = "External Secrets must be scoped to <cluster>/*."
  }
}

run "internal_alb_refuses_the_internet" {
  command = plan

  variables {
    internal_ingress_cidrs = ["0.0.0.0/0"]
  }

  expect_failures = [var.internal_ingress_cidrs]
}

run "argocd_needs_istio" {
  command = plan

  variables {
    addons = { istio = false }
  }

  expect_failures = [var.addons]
}
