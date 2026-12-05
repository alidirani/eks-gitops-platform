data "aws_partition" "current" {}

data "aws_region" "current" {}

data "aws_caller_identity" "current" {}

data "aws_vpc" "this" {
  id = var.vpc_id
}

locals {
  is_prod   = var.environment_tier == "prod"
  partition = data.aws_partition.current.partition
  region    = data.aws_region.current.region
  replicas  = local.is_prod ? 2 : 1

  # Pinned chart versions (checked December 2026). Bump them in a pull request and
  # let CI validate; Renovate can open those pull requests for you.
  chart_versions = merge({
    karpenter                    = "1.15.3"
    aws_load_balancer_controller = "3.7.1"
    external_secrets             = "2.15.0"
    argo_cd                      = "10.20.4"
    argocd_image_updater         = "1.5.0"
    istio                        = "1.30.9"
    kube_prometheus_stack        = "94.5.0"
    loki                         = "7.7.0"
    alloy                        = "1.16.0"
    keda                         = "2.21.1"
    vpa                          = "5.2.1"
  }, var.chart_versions)

  # Secrets this cluster may read from Secrets Manager all live under "<cluster>/".
  secrets_prefix = "${var.cluster_name}/"
  secrets_arn    = "arn:${local.partition}:secretsmanager:${local.region}:${data.aws_caller_identity.current.account_id}:secret:${var.cluster_name}/*"
}

data "aws_iam_policy_document" "pod_identity_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]

    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

# gp3 is cheaper and faster than gp2; make it the default for every PersistentVolumeClaim.
resource "kubernetes_storage_class_v1" "gp3" {
  metadata {
    name = "gp3"
    annotations = {
      "storageclass.kubernetes.io/is-default-class" = "true"
    }
  }

  storage_provisioner    = "ebs.csi.aws.com"
  reclaim_policy         = "Delete"
  allow_volume_expansion = true
  volume_binding_mode    = "WaitForFirstConsumer"

  parameters = {
    type      = "gp3"
    encrypted = "true"
    fsType    = "ext4"
  }
}

resource "aws_eks_addon" "cert_manager" {
  count = var.addons.cert_manager ? 1 : 0

  cluster_name                = var.cluster_name
  addon_name                  = "cert-manager"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  tags = var.tags
}
