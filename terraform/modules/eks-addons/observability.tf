# Metrics: kube-prometheus-stack (Prometheus, Alertmanager, Grafana).
# Logs: Grafana Alloy on every node ships pod logs to Loki.
# Grafana is on the internal gateway; its admin password comes from Secrets Manager.

resource "kubectl_manifest" "monitoring_namespace" {
  count = var.addons.observability ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "v1"
    kind       = "Namespace"
    metadata   = { name = "monitoring" }
  })
}

# Secrets Manager secret "<cluster>/grafana-admin": {"username": "...", "password": "..."}
resource "kubectl_manifest" "grafana_admin" {
  count = var.addons.observability ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "external-secrets.io/v1"
    kind       = "ExternalSecret"
    metadata   = { name = "grafana-admin", namespace = "monitoring" }
    spec = {
      refreshInterval = "1h"
      secretStoreRef  = { kind = "ClusterSecretStore", name = "aws-secrets-manager" }
      target          = { name = "grafana-admin" }
      data = [
        { secretKey = "admin-user", remoteRef = { key = "${local.secrets_prefix}grafana-admin", property = "username" } },
        { secretKey = "admin-password", remoteRef = { key = "${local.secrets_prefix}grafana-admin", property = "password" } },
      ]
    }
  })

  depends_on = [kubectl_manifest.monitoring_namespace, kubectl_manifest.cluster_secret_store]
}

resource "helm_release" "kube_prometheus_stack" {
  count = var.addons.observability ? 1 : 0

  name       = "kube-prometheus-stack"
  namespace  = "monitoring"
  repository = "https://prometheus-community.github.io/helm-charts"
  chart      = "kube-prometheus-stack"
  version    = local.chart_versions.kube_prometheus_stack
  timeout    = 900

  values = [templatefile("${path.module}/values/kube-prometheus-stack.yaml", {
    cluster_name = var.cluster_name
    retention    = local.is_prod ? "15d" : "7d"
  })]

  depends_on = [kubectl_manifest.grafana_admin, kubernetes_storage_class_v1.gp3]
}

resource "helm_release" "loki" {
  count = var.addons.observability ? 1 : 0

  name       = "loki"
  namespace  = "monitoring"
  repository = "https://grafana.github.io/helm-charts"
  chart      = "loki"
  version    = local.chart_versions.loki
  timeout    = 900

  values = [templatefile("${path.module}/values/loki.yaml", {
    retention = local.is_prod ? "720h" : "168h"
  })]

  depends_on = [kubectl_manifest.monitoring_namespace, kubernetes_storage_class_v1.gp3]
}

resource "helm_release" "alloy" {
  count = var.addons.observability ? 1 : 0

  name       = "alloy"
  namespace  = "monitoring"
  repository = "https://grafana.github.io/helm-charts"
  chart      = "alloy"
  version    = local.chart_versions.alloy

  values = [file("${path.module}/values/alloy.yaml")]

  depends_on = [helm_release.loki]
}

resource "kubectl_manifest" "grafana_virtual_service" {
  count = var.addons.observability && var.addons.istio ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "networking.istio.io/v1"
    kind       = "VirtualService"
    metadata   = { name = "grafana", namespace = "monitoring" }
    spec = {
      hosts    = ["grafana.${var.domains.internal}"]
      gateways = ["istio-system/internal"]
      http     = [{ route = [{ destination = { host = "kube-prometheus-stack-grafana", port = { number = 80 } } }] }]
    }
  })

  depends_on = [helm_release.kube_prometheus_stack, kubectl_manifest.gateway]
}
