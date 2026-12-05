output "alb_security_group_ids" {
  description = "Security group of each load balancer (public, internal)."
  value       = { for k, sg in aws_security_group.alb : k => sg.id }
}

output "load_balancer_names" {
  description = "Names of the ALBs the controller creates, to look them up (for example for API Gateway)."
  value       = { for k in keys(local.gateways) : k => "${var.cluster_name}-${k}" }
}

output "urls" {
  description = "Internal tool URLs (VPN only)."
  value = {
    argocd  = var.addons.argocd ? "https://argocd.${var.domains.internal}" : null
    grafana = var.addons.observability && var.addons.istio ? "https://grafana.${var.domains.internal}" : null
  }
}

output "karpenter_node_role_name" {
  description = "IAM role of Karpenter nodes."
  value       = var.addons.karpenter ? module.karpenter[0].node_iam_role_name : null
}

output "secrets_prefix" {
  description = "Secrets Manager prefix this cluster can read through External Secrets."
  value       = local.secrets_prefix
}
