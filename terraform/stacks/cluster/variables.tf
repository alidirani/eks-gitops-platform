variable "name" {
  description = "Project name, for example \"acme\". Resources are named <name>-<environment>."
  type        = string
}

variable "environment" {
  description = "Environment name, for example \"staging\" or \"prod\"."
  type        = string
}

variable "environment_tier" {
  description = "\"prod\" or \"nonprod\": NAT per AZ, database protection and readers follow it."
  type        = string
}

variable "region" {
  description = "AWS region."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR of the VPC."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version of the cluster."
  type        = string
  default     = "1.34"
}

variable "api_access_cidrs" {
  description = "Networks that may reach the Kubernetes API publicly (VPN egress). Empty keeps it private."
  type        = list(string)
  default     = []
}

variable "admin_principal_arns" {
  description = "IAM roles with cluster-admin rights."
  type        = list(string)
}

variable "viewer_principal_arns" {
  description = "IAM roles with read-only access."
  type        = list(string)
  default     = []
}

variable "system_node_instance_types" {
  description = "Graviton instance types for the system node group."
  type        = list(string)
  default     = ["t4g.large"]
}

variable "database_instance_class" {
  description = "Aurora instance class; \"db.serverless\" for Serverless v2."
  type        = string
  default     = "db.serverless"
}
