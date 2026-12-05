variable "cluster_name" {
  description = "EKS cluster to install into."
  type        = string
}

variable "environment" {
  description = "Environment name, for example \"staging\". Selects gitops/apps/<environment>."
  type        = string
}

variable "environment_tier" {
  description = "\"prod\" runs Karpenter nodes on-demand and add-ons with more replicas; \"nonprod\" lets Karpenter use Spot."
  type        = string

  validation {
    condition     = contains(["prod", "nonprod"], var.environment_tier)
    error_message = "environment_tier must be \"prod\" or \"nonprod\"."
  }
}

variable "vpc_id" {
  description = "VPC of the cluster."
  type        = string
}

variable "domains" {
  description = "Public apps live under public (behind the internet-facing ALB); tools like ArgoCD and Grafana under internal (VPN only)."
  type = object({
    public   = string
    internal = string
  })
}

variable "certificate_arn" {
  description = "ACM certificate covering *.<public> and *.<internal>."
  type        = string
}

variable "public_ingress_cidrs" {
  description = "Who may reach the public load balancer. Behind Cloudflare, list Cloudflare's ranges so nobody can bypass it."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "internal_ingress_cidrs" {
  description = "Who may reach the internal load balancer: your VPN's ranges."
  type        = list(string)

  validation {
    condition     = !contains(var.internal_ingress_cidrs, "0.0.0.0/0")
    error_message = "The internal load balancer is for the VPN only; don't open it to everyone."
  }
}

variable "alb_idle_timeout" {
  description = "Load balancer idle timeout in seconds. Long-lived streams (SSE, websockets) need more than 60."
  type        = number
  default     = 600
}

variable "addons" {
  description = "Which add-ons to install."
  type = object({
    karpenter            = optional(bool, true)
    istio                = optional(bool, true)
    argocd               = optional(bool, true)
    argocd_image_updater = optional(bool, false)
    external_secrets     = optional(bool, true)
    cert_manager         = optional(bool, true)
    observability        = optional(bool, true)
    keda                 = optional(bool, false)
    vpa                  = optional(bool, true)
  })
  default = {}

  validation {
    condition     = !var.addons.argocd || var.addons.istio
    error_message = "ArgoCD is exposed through the internal Istio gateway; enable istio too."
  }

  validation {
    condition     = !var.addons.observability || var.addons.external_secrets
    error_message = "Grafana's admin password comes from External Secrets; enable external_secrets too."
  }
}

variable "karpenter" {
  description = "Karpenter settings. Pin ami_alias (for example \"al2023@v20261120\") in prod so node images change only when you decide."
  type = object({
    ami_alias = optional(string, "al2023@latest")
    cpu_limit = optional(number, 64)
  })
  default = {}
}

variable "gitops" {
  description = "Repository ArgoCD syncs from. github_app_secret names a Secrets Manager secret (under <cluster>/) holding a GitHub App's id, installation id and private key."
  type = object({
    repo_url          = string
    revision          = optional(string, "main")
    github_app_secret = optional(string)
  })
  default = null
}

variable "chart_versions" {
  description = "Override pinned Helm chart versions, by chart key (see locals.tf)."
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Tags added to AWS resources."
  type        = map(string)
  default     = {}
}
