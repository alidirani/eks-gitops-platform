# Karpenter provisions nodes for workloads: right-sized, Graviton where the image
# allows, Spot in non-prod, and consolidated when they're no longer needed.

module "karpenter" {
  source  = "terraform-aws-modules/eks/aws//modules/karpenter"
  version = "~> 21.30"
  count   = var.addons.karpenter ? 1 : 0

  cluster_name                    = var.cluster_name
  namespace                       = "kube-system"
  create_pod_identity_association = true

  node_iam_role_additional_policies = {
    AmazonSSMManagedInstanceCore = "arn:${local.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
  }

  tags = var.tags
}

resource "helm_release" "karpenter" {
  count = var.addons.karpenter ? 1 : 0

  name       = "karpenter"
  namespace  = "kube-system"
  repository = "oci://public.ecr.aws/karpenter"
  chart      = "karpenter"
  version    = local.chart_versions.karpenter
  wait       = true
  timeout    = 900

  values = [templatefile("${path.module}/values/karpenter.yaml", {
    cluster_name       = var.cluster_name
    interruption_queue = module.karpenter[0].queue_name
    replicas           = local.replicas
  })]
}

resource "kubectl_manifest" "karpenter_node_class" {
  count = var.addons.karpenter ? 1 : 0

  yaml_body = templatefile("${path.module}/values/karpenter-node-class.yaml", {
    cluster_name   = var.cluster_name
    node_role_name = module.karpenter[0].node_iam_role_name
    ami_alias      = var.karpenter.ami_alias
  })

  depends_on = [helm_release.karpenter]
}

resource "kubectl_manifest" "karpenter_node_pool" {
  count = var.addons.karpenter ? 1 : 0

  yaml_body = templatefile("${path.module}/values/karpenter-node-pool.yaml", {
    capacity_types = jsonencode(local.is_prod ? ["on-demand"] : ["spot", "on-demand"])
    cpu_limit      = var.karpenter.cpu_limit
  })

  depends_on = [kubectl_manifest.karpenter_node_class]
}
