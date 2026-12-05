# Example values. 111122223333 and 203.0.113.0/24 are AWS and IETF documentation placeholders.
name             = "acme"
environment      = "staging"
environment_tier = "nonprod"
region           = "eu-west-1"
vpc_cidr         = "10.20.0.0/16"

api_access_cidrs     = ["203.0.113.10/32"] # VPN egress IP
admin_principal_arns = ["arn:aws:iam::111122223333:role/platform-admins"]
