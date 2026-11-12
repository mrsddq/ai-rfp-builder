# ============================================================================
# IAM ROLE FOR PROVISIONING BOX
# ============================================================================
# Allows the EC2 instance to provision resources in the NeGD AWS account
# by assuming a cross-account role

resource "aws_iam_role" "provisioning_box" {
  name               = "${local.name}-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = local.tags
}

# SSM access for Session Manager connectivity (zero SSH keys)
resource "aws_iam_role_policy_attachment" "ssm_access" {
  role       = aws_iam_role.provisioning_box.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# CloudWatch Logs agent for detailed monitoring and debugging
resource "aws_iam_role_policy_attachment" "cloudwatch_logs" {
  role       = aws_iam_role.provisioning_box.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

# Allow reading secrets for AWS credentials to assume NeGD role
resource "aws_iam_role_policy" "provisioning_baseline" {
  name   = "${local.name}-baseline-policy"
  role   = aws_iam_role.provisioning_box.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadSecretsManager"
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret",
          "secretsmanager:ListSecrets"
        ]
        Resource = "arn:aws:secretsmanager:*:*:secret:provisioning-box/*"
      },
      {
        Sid    = "AssumeNEGDRole"
        Effect = "Allow"
        Action = [
          "sts:AssumeRole",
          "sts:GetCallerIdentity"
        ]
        Resource = "arn:aws:iam::*:role/NeGD-*"
      },
      {
        Sid    = "CloudWatchMetrics"
        Effect = "Allow"
        Action = [
          "cloudwatch:PutMetricData"
        ]
        Resource = "*"
      },
      {
        Sid    = "S3Terraform"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket",
          "s3:GetBucketLocation"
        ]
        Resource = [
          "arn:aws:s3:::negd-tf-infra-state-prod",
          "arn:aws:s3:::negd-tf-infra-state-prod/*"
        ]
      }
    ]
  })
}

resource "aws_iam_instance_profile" "provisioning_box" {
  name = "${local.name}-profile"
  role = aws_iam_role.provisioning_box.name
}

# ============================================================================
# SECURITY GROUP FOR PROVISIONING BOX
# ============================================================================
# Minimal ingress - no SSH exposed, SSM only via Systems Manager
# Egress to everything (needed for downloading packages, reaching AWS APIs, etc.)

resource "aws_security_group" "provisioning_box" {
  name        = "${local.name}-sg"
  description = "Security group for provisioning box (SSM access only, no SSH exposed)"
  vpc_id      = data.aws_vpc.shared.id

  tags = local.tags
}

# Allow all outbound traffic (needed for package downloads, AWS API calls, git clones)
resource "aws_vpc_security_group_egress_rule" "provisioning_box_egress_all" {
  security_group_id = aws_security_group.provisioning_box.id

  description = "Allow all outbound traffic for provisioning"
  ip_protocol = "-1"
  cidr_ipv4   = "0.0.0.0/0"

  tags = {
    Name = "${local.name}-egress-all"
  }
}

# Optional: Allow inbound HTTPS (443) for git clone operations via HTTPS
# (Some organizations require this for internal package mirrors)
resource "aws_vpc_security_group_ingress_rule" "provisioning_box_https" {
  security_group_id = aws_security_group.provisioning_box.id

  description = "HTTPS inbound (for HTTPS git, package managers, API calls)"
  from_port   = 443
  to_port     = 443
  ip_protocol = "tcp"
  cidr_ipv4   = "0.0.0.0/0"

  tags = {
    Name = "${local.name}-ingress-https"
  }
}

# DNS resolution inbound (for DNS queries)
resource "aws_vpc_security_group_ingress_rule" "provisioning_box_dns" {
  security_group_id = aws_security_group.provisioning_box.id

  description = "DNS inbound"
  from_port   = 53
  to_port     = 53
  ip_protocol = "udp"
  cidr_ipv4   = "0.0.0.0/0"

  tags = {
    Name = "${local.name}-ingress-dns"
  }
}

# ============================================================================
# EC2 INSTANCE - PROVISIONING BOX
# ============================================================================

resource "aws_instance" "provisioning_box" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = local.subnet_id
  vpc_security_group_ids = [aws_security_group.provisioning_box.id]
  iam_instance_profile   = aws_iam_instance_profile.provisioning_box.name

  # No public IP - access via SSM Session Manager
  associate_public_ip_address = false

  # User data script (with variable substitution)
  user_data_base64 = base64encode(templatefile(
    "${path.module}/user-data.sh",
    {
      OWNER_USERNAME   = var.owner_username
      VAULT_VERSION    = var.vault_version
      TERRAFORM_VERSION = var.terraform_version
    }
  ))

  # EBS configuration as per requirements: 120GB gp3, encrypted
  root_block_device {
    volume_size           = var.root_volume_size_gb
    volume_type           = var.root_volume_type
    encrypted             = true
    delete_on_termination = true
    throughput            = 125      # gp3 baseline
    iops                  = 3000      # gp3 baseline

    tags = {
      Name = "${local.name}-root-volume"
    }
  }

  # Metadata options: IMDSv2 required (security best practice)
  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
    http_endpoint               = "enabled"
  }

  # Monitoring
  monitoring = true

  # Lifecycle: Don't update if AMI changes (allows rolling updates)
  lifecycle {
    ignore_changes = [ami]
  }

  tags = merge(
    local.tags,
    {
      "Purpose" = "Provisioning"
      "Component" = "Infrastructure"
    }
  )

  depends_on = [
    aws_iam_instance_profile.provisioning_box
  ]
}

# ============================================================================
# OUTPUTS
# ============================================================================

output "provisioning_box_instance_id" {
  description = "EC2 Instance ID of the provisioning box"
  value       = aws_instance.provisioning_box.id
}

output "provisioning_box_private_ip" {
  description = "Private IP address of the provisioning box"
  value       = aws_instance.provisioning_box.private_ip
}

output "provisioning_box_availability_zone" {
  description = "Availability zone of the provisioning box"
  value       = aws_instance.provisioning_box.availability_zone
}

output "provisioning_box_role_arn" {
  description = "ARN of the IAM role for the provisioning box"
  value       = aws_iam_role.provisioning_box.arn
}

output "provisioning_box_ami_id" {
  description = "AMI ID used for the provisioning box"
  value       = data.aws_ami.ubuntu.id
}

output "provisioning_box_security_group_id" {
  description = "Security group ID of the provisioning box"
  value       = aws_security_group.provisioning_box.id
}

output "provisioning_box_vpc_id" {
  description = "VPC ID where provisioning box is deployed"
  value       = data.aws_vpc.shared.id
}

output "provisioning_box_subnet_id" {
  description = "Subnet ID where provisioning box is deployed"
  value       = aws_instance.provisioning_box.subnet_id
}

output "ssm_session_command" {
  description = "AWS SSM Session Manager command to connect to provisioning box"
  value       = "aws ssm start-session --target ${aws_instance.provisioning_box.id} --region ${var.region}"
}

output "provisioning_box_all_details" {
  description = "Complete details of the provisioning box"
  value = {
    instance_id        = aws_instance.provisioning_box.id
    private_ip         = aws_instance.provisioning_box.private_ip
    availability_zone  = aws_instance.provisioning_box.availability_zone
    security_group_id  = aws_security_group.provisioning_box.id
    role_arn           = aws_iam_role.provisioning_box.arn
    ami_id             = data.aws_ami.ubuntu.id
    instance_type      = var.instance_type
    root_volume_gb     = var.root_volume_size_gb
    owner              = var.owner
    owner_username     = var.owner_username
    vpc_id             = data.aws_vpc.shared.id
    region             = var.region
  }
}
