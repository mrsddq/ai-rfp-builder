data "aws_vpc" "shared" {
  cidr_block = var.vpc_cidr
}

data "aws_subnets" "private" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.shared.id]
  }

  filter {
    name   = "tag:Name"
    values = [for k, v in var.private_subnet_tags : v]
  }
}

# Canonical Ubuntu LTS x86_64 AMI (standard for provisioning box)
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["000000000000"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# Current AWS account ID
data "aws_caller_identity" "current" {}

# Current AWS region info
data "aws_region" "current" {}
