variable "name" {
  description = "Name of the API."
  type        = string
}

variable "vpc_id" {
  description = "VPC of the internal load balancer."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets for the VPC link."
  type        = list(string)
}

variable "internal_alb_listener_arn" {
  description = "Listener of the internal load balancer that API Gateway forwards to."
  type        = string
}

variable "internal_alb_security_group_id" {
  description = "Security group of the internal load balancer."
  type        = string
}

variable "internal_alb_port" {
  description = "Port of that listener."
  type        = number
  default     = 80
}

variable "routes" {
  description = "Path prefix => backend Host header. ANY /<prefix>/{proxy+} is forwarded with that Host."
  type = map(object({
    host        = string
    require_jwt = optional(bool, false)
  }))
}

variable "jwt" {
  description = "JWT authorizer settings, needed when any route sets require_jwt."
  type = object({
    issuer   = string
    audience = list(string)
  })
  default = null

  validation {
    condition     = var.jwt == null || startswith(try(var.jwt.issuer, ""), "https://")
    error_message = "The JWT issuer must be an https:// URL."
  }
}

variable "allowed_origins" {
  description = "Browser origins allowed by CORS."
  type        = list(string)
  default     = []
}

variable "throttling" {
  description = "Default throttling for every route."
  type = object({
    burst = number
    rate  = number
  })
  default = { burst = 200, rate = 100 }
}

variable "log_retention_days" {
  description = "Days to keep access logs."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
