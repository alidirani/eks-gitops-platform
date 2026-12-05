mock_provider "aws" {
  source = "../../tests/mocks/aws"
}

variables {
  name                       = "acme-test"
  environment_tier           = "nonprod"
  vpc_id                     = "vpc-123"
  subnet_ids                 = ["subnet-a", "subnet-b"]
  allowed_security_group_ids = ["sg-cluster"]
}

run "nonprod_is_cheap_and_disposable" {
  command = plan

  assert {
    condition     = aws_rds_cluster.this.deletion_protection == false && aws_rds_cluster.this.skip_final_snapshot
    error_message = "Non-prod databases can be deleted without a final snapshot."
  }

  assert {
    condition     = aws_rds_cluster.this.manage_master_user_password
    error_message = "RDS must own the master password in Secrets Manager."
  }

  assert {
    condition     = alltrue([for i in aws_rds_cluster_instance.this : i.publicly_accessible == false])
    error_message = "No instance may be publicly accessible."
  }

  assert {
    condition     = length(aws_rds_cluster.this.serverlessv2_scaling_configuration) == 1
    error_message = "db.serverless needs a Serverless v2 capacity range."
  }

  assert {
    condition     = keys(aws_vpc_security_group_ingress_rule.from_clients) == ["sg-cluster"]
    error_message = "Only the listed security groups may connect."
  }
}

run "prod_is_protected" {
  command = plan

  variables {
    environment_tier = "prod"
    instance_class   = "db.r7g.large"
    reader_count     = 1
  }

  assert {
    condition     = aws_rds_cluster.this.deletion_protection && !aws_rds_cluster.this.skip_final_snapshot
    error_message = "Prod needs deletion protection and a final snapshot."
  }

  assert {
    condition     = aws_rds_cluster.this.backup_retention_period == 14
    error_message = "Prod keeps 14 days of backups."
  }

  assert {
    condition     = length(aws_rds_cluster_instance.this) == 2
    error_message = "One writer plus one reader."
  }
}
