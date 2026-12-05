output "urls" {
  description = "Internal tool URLs (VPN only)."
  value       = module.addons.urls
}

output "api_endpoint" {
  description = "Public API Gateway URL, when enabled."
  value       = var.api_gateway == null ? null : module.api_gateway[0].endpoint
}

output "secrets_prefix" {
  description = "Put application secrets under this Secrets Manager prefix."
  value       = module.addons.secrets_prefix
}
