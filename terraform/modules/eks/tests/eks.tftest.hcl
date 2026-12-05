mock_provider "aws" {
  source = "../../tests/mocks/aws"
}

variables {
  name                 = "acme-test"
  subnet_ids           = ["subnet-a", "subnet-b", "subnet-c"]
  admin_principal_arns = ["arn:aws:iam::111122223333:role/platform-admins"]
}

run "api_is_private_and_secrets_are_encrypted_by_default" {
  command = plan

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_public_access == false
    error_message = "With no public_access_cidrs the API endpoint must be private."
  }

  assert {
    condition     = aws_eks_cluster.this.access_config[0].authentication_mode == "API"
    error_message = "Access is managed with access entries, not the aws-auth ConfigMap."
  }

  assert {
    condition     = aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions == false
    error_message = "Whoever runs Terraform must not get a hidden admin grant."
  }

  assert {
    condition     = one(aws_eks_cluster.this.encryption_config[0].resources) == "secrets"
    error_message = "Kubernetes secrets must be envelope-encrypted with KMS."
  }

  assert {
    condition     = length(aws_eks_access_policy_association.admin) == 1
    error_message = "Each admin principal gets one access entry with the admin policy."
  }

  assert {
    condition     = aws_eks_node_group.system.ami_type == "AL2023_ARM_64_STANDARD"
    error_message = "The system node group runs on Graviton."
  }

  assert {
    condition     = jsondecode(aws_eks_addon.before_nodes["vpc-cni"].configuration_values).enableNetworkPolicy == "true"
    error_message = "NetworkPolicy enforcement must be on in the VPC CNI."
  }
}

run "listed_networks_open_the_public_endpoint" {
  command = plan

  variables {
    public_access_cidrs = ["203.0.113.10/32"]
  }

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_public_access
    error_message = "Listing networks should open the public endpoint to them."
  }
}

run "the_whole_internet_is_refused" {
  command = plan

  variables {
    public_access_cidrs = ["0.0.0.0/0"]
  }

  expect_failures = [var.public_access_cidrs]
}
