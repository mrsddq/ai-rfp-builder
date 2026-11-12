data "aws_caller_identity" "current" {}

# Lookup existing shared VPC by CIDR
data "aws_vpc" "shared" {
  filter {
    name   = "cidr-block"
    values = [var.vpc_cidr]
  }
}

# Lookup private subnets in the shared VPC
data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.shared.id]
  }

  dynamic "filter" {
    for_each = var.private_subnet_tags
    content {
      name   = "tag:${filter.key}"
      values = [filter.value]
    }
  }
}

# Resolve AMI from SSM parameter (profile-selected or explicit override)
data "aws_ssm_parameter" "dlami" {
  name = local.effective_ami_ssm_parameter
}
