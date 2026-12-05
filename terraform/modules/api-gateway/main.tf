# A public HTTP API in front of the internal load balancer. Browsers and partners
# call API Gateway; it reaches the cluster privately through a VPC link, and sets
# the Host header so the internal Istio gateway routes to the right service.

resource "aws_apigatewayv2_api" "this" {
  name          = var.name
  protocol_type = "HTTP"
  description   = "Public API for ${var.name}, private link to the internal load balancer"

  cors_configuration {
    allow_origins     = var.allowed_origins
    allow_methods     = ["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS", "HEAD"]
    allow_headers     = ["authorization", "content-type", "x-api-key", "x-requested-with"]
    expose_headers    = ["content-type", "x-request-id"]
    allow_credentials = true
    max_age           = 86400
  }

  tags = var.tags
}

resource "aws_security_group" "vpc_link" {
  name_prefix = "${var.name}-vpc-link-"
  description = "API Gateway VPC link for ${var.name}"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-vpc-link" })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_egress_rule" "vpc_link_to_alb" {
  security_group_id            = aws_security_group.vpc_link.id
  description                  = "To the internal load balancer"
  referenced_security_group_id = var.internal_alb_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = var.internal_alb_port
  to_port                      = var.internal_alb_port
}

resource "aws_vpc_security_group_ingress_rule" "alb_from_vpc_link" {
  security_group_id            = var.internal_alb_security_group_id
  description                  = "From the API Gateway VPC link"
  referenced_security_group_id = aws_security_group.vpc_link.id
  ip_protocol                  = "tcp"
  from_port                    = var.internal_alb_port
  to_port                      = var.internal_alb_port
}

resource "aws_apigatewayv2_vpc_link" "this" {
  name               = var.name
  security_group_ids = [aws_security_group.vpc_link.id]
  subnet_ids         = var.subnet_ids

  tags = var.tags
}

resource "aws_apigatewayv2_authorizer" "jwt" {
  count = var.jwt == null ? 0 : 1

  api_id           = aws_apigatewayv2_api.this.id
  name             = "jwt"
  authorizer_type  = "JWT"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    issuer   = var.jwt.issuer
    audience = var.jwt.audience
  }
}

# One integration and one route per service: /<prefix>/anything -> <host>/anything
resource "aws_apigatewayv2_integration" "service" {
  for_each = var.routes

  api_id             = aws_apigatewayv2_api.this.id
  integration_type   = "HTTP_PROXY"
  integration_method = "ANY"
  integration_uri    = var.internal_alb_listener_arn
  connection_type    = "VPC_LINK"
  connection_id      = aws_apigatewayv2_vpc_link.this.id

  request_parameters = {
    "overwrite:header.host" = each.value.host
    "overwrite:path"        = "/$request.path.proxy"
  }
}

resource "aws_apigatewayv2_route" "service" {
  for_each = var.routes

  api_id             = aws_apigatewayv2_api.this.id
  route_key          = "ANY /${each.key}/{proxy+}"
  target             = "integrations/${aws_apigatewayv2_integration.service[each.key].id}"
  authorization_type = each.value.require_jwt ? "JWT" : "NONE"
  authorizer_id      = each.value.require_jwt ? aws_apigatewayv2_authorizer.jwt[0].id : null
}

resource "aws_cloudwatch_log_group" "access" {
  name              = "/aws/apigateway/${var.name}"
  retention_in_days = var.log_retention_days

  tags = var.tags
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.this.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_burst_limit = var.throttling.burst
    throttling_rate_limit  = var.throttling.rate
  }

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.access.arn
    format = jsonencode({
      requestId      = "$context.requestId"
      ip             = "$context.identity.sourceIp"
      method         = "$context.httpMethod"
      route          = "$context.routeKey"
      status         = "$context.status"
      latencyMs      = "$context.responseLatency"
      integrationErr = "$context.integrationErrorMessage"
    })
  }

  tags = var.tags
}
