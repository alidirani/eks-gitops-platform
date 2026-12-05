# KEDA scales workloads on events (queue depth, stream lag); the VPA only recommends
# requests and limits, so right-sizing stays a reviewed change in Git.

resource "helm_release" "keda" {
  count = var.addons.keda ? 1 : 0

  name             = "keda"
  namespace        = "keda"
  create_namespace = true
  repository       = "https://kedacore.github.io/charts"
  chart            = "keda"
  version          = local.chart_versions.keda
}

resource "helm_release" "vpa" {
  count = var.addons.vpa ? 1 : 0

  name             = "vpa"
  namespace        = "vpa"
  create_namespace = true
  repository       = "https://charts.fairwinds.com/stable"
  chart            = "vpa"
  version          = local.chart_versions.vpa

  values = [yamlencode({
    recommender         = { enabled = true }
    updater             = { enabled = false }
    admissionController = { enabled = false }
  })]
}
