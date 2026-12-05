variable "name" {
  description = "Name prefix for every network resource."
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster that will use this network. Private subnets are tagged for its Karpenter node discovery."
  type        = string
}

variable "cidr_block" {
  description = "CIDR block of the VPC. Subnets are /24s carved from it."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.cidr_block)) && tonumber(split("/", var.cidr_block)[1]) <= 16
    error_message = "cidr_block must be a valid CIDR of /16 or larger, so the /24 subnets fit."
  }
}

variable "az_count" {
  description = "How many availability zones to spread subnets across."
  type        = number
  default     = 3

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "single_nat_gateway" {
  description = "One NAT gateway for all AZs (cheaper, fine for non-prod) instead of one per AZ."
  type        = bool
  default     = true
}

variable "flow_logs_retention_days" {
  description = "Days to keep VPC flow logs of rejected traffic. 0 turns flow logs off."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
