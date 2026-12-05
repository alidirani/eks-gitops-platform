variable "cluster_name" {
  description = "Cluster created by the cluster stack."
  type        = string
}

variable "environment" {
  description = "Environment name; ArgoCD syncs gitops/apps/<environment>."
  type        = string
}

variable "environment_tier" {
  description = "\"prod\" or \"nonprod\"."
  type        = string
}

variable "region" {
  description = "AWS region."
  type        = string
}

variable "domains" {
  description = "Public and internal (VPN) domains."
  type = object({
    public   = string
    internal = string
  })
}

variable "certificate_arn" {
  description = "ACM certificate covering both domains."
  type        = string
}

variable "public_ingress_cidrs" {
  description = "Who may reach the public load balancer."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "internal_ingress_cidrs" {
  description = "Your VPN ranges."
  type        = list(string)
}

variable "addons" {
  description = "Add-on switches (see the eks-addons module)."
  type        = any
  default     = {}
}

variable "karpenter" {
  description = "Karpenter settings (see the eks-addons module)."
  type        = any
  default     = {}
}

variable "gitops" {
  description = "GitOps repository for ArgoCD."
  type = object({
    repo_url          = string
    revision          = optional(string, "main")
    github_app_secret = optional(string)
  })
  default = null
}

variable "api_gateway" {
  description = "Optional public API in front of the internal ALB. Set it on the second apply."
  type = object({
    routes = map(object({
      host        = string
      require_jwt = optional(bool, false)
    }))
    jwt = optional(object({
      issuer   = string
      audience = list(string)
    }))
    allowed_origins = optional(list(string), [])
  })
  default = null
}
