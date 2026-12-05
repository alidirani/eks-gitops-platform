output "endpoint" {
  description = "Public URL of the API."
  value       = aws_apigatewayv2_api.this.api_endpoint
}

output "api_id" {
  description = "ID of the API, for a custom domain mapping."
  value       = aws_apigatewayv2_api.this.id
}
