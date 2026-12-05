# External Secrets Operator: syncs AWS Secrets Manager into Kubernetes Secrets.
# It can read only secrets named "<cluster>/...", never the rest of the account.

resource "aws_iam_role" "external_secrets" {
  count = var.addons.external_secrets ? 1 : 0

  name               = "${var.cluster_name}-external-secrets"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json

  tags = var.tags
}

data "aws_iam_policy_document" "external_secrets" {
  statement {
    actions = [
      "secretsmanager:DescribeSecret",
      "secretsmanager:GetResourcePolicy",
      "secretsmanager:GetSecretValue",
      "secretsmanager:ListSecretVersionIds",
    ]
    resources = [local.secrets_arn]
  }
}

resource "aws_iam_role_policy" "external_secrets" {
  count = var.addons.external_secrets ? 1 : 0

  name   = "read-own-cluster-secrets"
  role   = aws_iam_role.external_secrets[0].id
  policy = data.aws_iam_policy_document.external_secrets.json
}

resource "aws_eks_pod_identity_association" "external_secrets" {
  count = var.addons.external_secrets ? 1 : 0

  cluster_name    = var.cluster_name
  namespace       = "external-secrets"
  service_account = "external-secrets"
  role_arn        = aws_iam_role.external_secrets[0].arn

  tags = var.tags
}

resource "helm_release" "external_secrets" {
  count = var.addons.external_secrets ? 1 : 0

  name             = "external-secrets"
  namespace        = "external-secrets"
  create_namespace = true
  repository       = "https://charts.external-secrets.io"
  chart            = "external-secrets"
  version          = local.chart_versions.external_secrets
  wait             = true

  values = [yamlencode({
    installCRDs    = true
    replicaCount   = local.replicas
    serviceAccount = { create = true, name = "external-secrets" }
  })]

  depends_on = [aws_eks_pod_identity_association.external_secrets]
}

resource "kubectl_manifest" "cluster_secret_store" {
  count = var.addons.external_secrets ? 1 : 0

  yaml_body = yamlencode({
    apiVersion = "external-secrets.io/v1"
    kind       = "ClusterSecretStore"
    metadata   = { name = "aws-secrets-manager" }
    spec = {
      provider = {
        aws = {
          service = "SecretsManager"
          region  = local.region
        }
      }
    }
  })

  depends_on = [helm_release.external_secrets]
}
