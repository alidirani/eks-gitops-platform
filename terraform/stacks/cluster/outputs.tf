output "cluster_name" {
  description = "EKS cluster name, input to the platform stack."
  value       = module.eks.name
}

output "kubeconfig_command" {
  description = "Configure kubectl for this cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.name}"
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.network.vpc_id
}

output "nat_public_ips" {
  description = "Outbound IPs of the cluster, for partner allowlists."
  value       = module.network.nat_public_ips
}

output "database_endpoint" {
  description = "Aurora writer endpoint."
  value       = module.database.endpoint
}

output "database_master_secret_arn" {
  description = "Secrets Manager secret with the database master credentials (managed by RDS)."
  value       = module.database.master_user_secret_arn
}
