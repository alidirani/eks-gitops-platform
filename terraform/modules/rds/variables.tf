variable "name" {
  description = "Cluster identifier, for example \"acme-staging\"."
  type        = string
}

variable "environment_tier" {
  description = "\"prod\" turns on deletion protection, a final snapshot and 14 days of backups."
  type        = string

  validation {
    condition     = contains(["prod", "nonprod"], var.environment_tier)
    error_message = "environment_tier must be \"prod\" or \"nonprod\"."
  }
}

variable "vpc_id" {
  description = "VPC of the database."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnets, in at least two AZs."
  type        = list(string)
}

variable "allowed_security_group_ids" {
  description = "Security groups allowed to connect, usually the EKS cluster security group."
  type        = list(string)
}

variable "engine_version" {
  description = "Aurora PostgreSQL version."
  type        = string
  default     = "17.9"
}

variable "database_name" {
  description = "Name of the first database."
  type        = string
  default     = "app"
}

variable "master_username" {
  description = "Master user. Its password is created and rotated by RDS in Secrets Manager."
  type        = string
  default     = "app_admin"
}

variable "instance_class" {
  description = "\"db.serverless\" for Aurora Serverless v2, or a provisioned class like \"db.r7g.large\"."
  type        = string
  default     = "db.serverless"
}

variable "serverless_capacity" {
  description = "Aurora Serverless v2 capacity range in ACUs."
  type = object({
    min = number
    max = number
  })
  default = { min = 0.5, max = 4 }
}

variable "reader_count" {
  description = "Readers in addition to the writer."
  type        = number
  default     = 0
}

variable "tags" {
  description = "Tags added to every resource."
  type        = map(string)
  default     = {}
}
