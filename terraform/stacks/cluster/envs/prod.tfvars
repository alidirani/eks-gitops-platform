# Example values. 111122223333 and 203.0.113.0/24 are AWS and IETF documentation placeholders.
name             = "acme"
environment      = "prod"
environment_tier = "prod"
region           = "eu-west-1"
vpc_cidr         = "10.30.0.0/16"

api_access_cidrs           = ["203.0.113.10/32"]
admin_principal_arns       = ["arn:aws:iam::111122223333:role/platform-admins"]
viewer_principal_arns      = ["arn:aws:iam::111122223333:role/developers"]
system_node_instance_types = ["m7g.large"]
database_instance_class    = "db.r7g.large"
