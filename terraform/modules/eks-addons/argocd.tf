# ArgoCD, reachable only on the internal (VPN) gateway. It reads the GitOps repository
# with a GitHub App whose key lives in Secrets Manager, not a user's password.

resource "helm_release" "argocd" {
  count = var.addons.argocd ? 1 : 0

  name             = "argo-cd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = local.chart_versions.argo_cd
  wait             = true
  timeout          = 900

  values = [yamlencode({
    global = {
      domain       = "argocd.${var.domains.internal}"
      nodeSelector = { "node-role" = "system" }
    }
    configs = {
      # TLS ends at the ALB; the hop from Istio to the server stays inside the cluster.
      params = { "server.insecure" = true }
      cm = {
        "timeout.reconciliation" = "120s"
        "exec.enabled"           = false
      }
    }
    dex           = { enabled = false }
    notifications = { enabled = false }
    controller    = { replicas = 1 }
    server        = { replicas = local.replicas }
    repoServer    = { replicas = local.replicas }
  })]
}

resource "kubectl_manifest" "argocd_virtual_service" {
  count = var.addons.argocd ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "networking.istio.io/v1"
    kind       = "VirtualService"
    metadata   = { name = "argocd-server", namespace = "argocd" }
    spec = {
      hosts    = ["argocd.${var.domains.internal}"]
      gateways = ["istio-system/internal"]
      http     = [{ route = [{ destination = { host = "argo-cd-argocd-server", port = { number = 80 } } }] }]
    }
  })

  depends_on = [helm_release.argocd, kubectl_manifest.gateway]
}

# Repository credentials from Secrets Manager: a JSON secret "<cluster>/<github_app_secret>"
# with appId, installationId and privateKey.
resource "kubectl_manifest" "argocd_repo_creds" {
  count = var.addons.argocd && try(var.gitops.github_app_secret, null) != null ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "external-secrets.io/v1"
    kind       = "ExternalSecret"
    metadata   = { name = "gitops-repo-creds", namespace = "argocd" }
    spec = {
      refreshInterval = "1h"
      secretStoreRef  = { kind = "ClusterSecretStore", name = "aws-secrets-manager" }
      target = {
        name = "gitops-repo-creds"
        template = {
          metadata = { labels = { "argocd.argoproj.io/secret-type" = "repo-creds" } }
          data = {
            type                    = "git"
            url                     = var.gitops.repo_url
            githubAppID             = "{{ .appId }}"
            githubAppInstallationID = "{{ .installationId }}"
            githubAppPrivateKey     = "{{ .privateKey }}"
          }
        }
      }
      dataFrom = [{ extract = { key = "${local.secrets_prefix}${var.gitops.github_app_secret}" } }]
    }
  })

  depends_on = [helm_release.argocd, kubectl_manifest.cluster_secret_store]
}

# App of apps: one Application that syncs every Application in gitops/apps/<environment>.
resource "kubectl_manifest" "argocd_root_app" {
  count = var.addons.argocd && var.gitops != null ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name       = "${var.environment}-root"
      namespace  = "argocd"
      finalizers = ["resources-finalizer.argocd.argoproj.io"]
    }
    spec = {
      project     = "default"
      destination = { server = "https://kubernetes.default.svc", namespace = "argocd" }
      source = {
        repoURL        = var.gitops.repo_url
        targetRevision = var.gitops.revision
        path           = "gitops/apps/${var.environment}"
      }
      syncPolicy = {
        automated   = { prune = true, selfHeal = true }
        syncOptions = ["ApplyOutOfSyncOnly=true"]
      }
    }
  })

  depends_on = [helm_release.argocd, kubectl_manifest.argocd_repo_creds]
}

# Optional: ArgoCD Image Updater, reading ECR through Pod Identity.
resource "aws_iam_role" "image_updater" {
  count = var.addons.argocd && var.addons.argocd_image_updater ? 1 : 0

  name               = "${var.cluster_name}-argocd-image-updater"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "image_updater" {
  count = var.addons.argocd && var.addons.argocd_image_updater ? 1 : 0

  role       = aws_iam_role.image_updater[0].name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"
}

resource "aws_eks_pod_identity_association" "image_updater" {
  count = var.addons.argocd && var.addons.argocd_image_updater ? 1 : 0

  cluster_name    = var.cluster_name
  namespace       = "argocd"
  service_account = "argocd-image-updater"
  role_arn        = aws_iam_role.image_updater[0].arn

  tags = var.tags
}

resource "helm_release" "argocd_image_updater" {
  count = var.addons.argocd && var.addons.argocd_image_updater ? 1 : 0

  name       = "argocd-image-updater"
  namespace  = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-image-updater"
  version    = local.chart_versions.argocd_image_updater

  values = [templatefile("${path.module}/values/argocd-image-updater.yaml", {
    region   = local.region
    registry = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${local.region}.amazonaws.com"
  })]

  depends_on = [helm_release.argocd, aws_eks_pod_identity_association.image_updater]
}
