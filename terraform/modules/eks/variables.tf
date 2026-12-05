variable "name" {
  description = "Cluster name."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version. Upgrade one minor version at a time (see docs/upgrade-runbook.md)."
  type        = string
  default     = "1.34"
}

variable "subnet_ids" {
  description = "Private subnets for the control plane ENIs and the system nodes."
  type        = list(string)
}

variable "public_access_cidrs" {
  description = "Networks that may reach the Kubernetes API from the internet, for example your VPN's egress IPs. Empty keeps the endpoint private."
  type        = list(string)
  default     = []

  validation {
    condition     = !contains(var.public_access_cidrs, "0.0.0.0/0")
    error_message = "Don't open the Kubernetes API to the whole internet; list your VPN or office ranges."
  }
}

variable "admin_principal_arns" {
  description = "IAM roles or users with cluster-admin rights (access entries)."
  type        = list(string)
  default     = []
}

variable "viewer_principal_arns" {
  description = "IAM roles or users with read-only access."
  type        = list(string)
  default     = []
}

variable "control_plane_logs" {
  description = "Control-plane log types sent to CloudWatch."
  type        = list(string)
  default     = ["api", "audit", "authenticator"]
}

variable "control_plane_log_retention_days" {
  description = "Days to keep control-plane logs."
  type        = number
  default     = 30
}

variable "system_node_instance_types" {
  description = "Graviton instance types for the system node group."
  type        = list(string)
  default     = ["t4g.large"]
}

variable "system_node_count" {
  description = "Size of the system node group."
  type = object({
    min = number
    max = number
  })
  default = { min = 2, max = 3 }
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
