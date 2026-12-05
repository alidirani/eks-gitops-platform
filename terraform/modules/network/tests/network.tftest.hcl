mock_provider "aws" {
  source = "../../tests/mocks/aws"
}

variables {
  name         = "acme-test"
  cluster_name = "acme-test"
}

run "subnets_are_tagged_for_load_balancers_and_karpenter" {
  command = plan

  assert {
    condition     = alltrue([for s in aws_subnet.public : s.tags["kubernetes.io/role/elb"] == "1"])
    error_message = "Public subnets need the elb role tag for internet-facing ALBs."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.private : s.tags["kubernetes.io/role/internal-elb"] == "1"])
    error_message = "Private subnets need the internal-elb role tag for internal ALBs."
  }

  assert {
    condition     = alltrue([for s in aws_subnet.private : s.tags["karpenter.sh/discovery"] == "acme-test"])
    error_message = "Karpenter finds node subnets by the discovery tag."
  }

  assert {
    condition     = length(aws_subnet.private) == 3
    error_message = "EKS networks default to three AZs."
  }
}
