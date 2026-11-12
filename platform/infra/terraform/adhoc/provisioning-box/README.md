# NeGD Provisioning Box - Terraform Module

An EC2-based provisioning box for managing NeGD RFP Builder infrastructure deployment from the hubble-dev account.

## Overview

This module deploys a provisioning box (EC2 instance) in the hubble-dev account that serves as a centralized provisioning point for NeGD infrastructure. The box includes:

- **HashiCorp Vault** — Secrets management for NeGD AWS account credentials
- **Terraform** — Infrastructure-as-Code deployment (via tfenv for version management)
- **Git** — Repository management and version control
- **AWS CLI** — AWS account operations and credential management
- **Python & boto3** — Additional provisioning automation

### Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                      hubble-dev Account                         │
│                                                                  │
│  ┌────────────────────────────────────────────────────────┐    │
│  │ VPC (10.75.0.0/16)                                    │    │
│  │  ┌──────────────────────────────────────────────────┐ │    │
│  │  │ Private Subnet                                  │ │    │
│  │  │  ┌──────────────────────────────────────────┐  │ │    │
│  │  │  │ Provisioning Box EC2 Instance           │  │ │    │
│  │  │  │  - Vault 1.17.0                         │  │ │    │
│  │  │  │  - Terraform + tfenv                    │  │ │    │
│  │  │  │  - Git                                  │  │ │    │
│  │  │  │  - IAM Role (AssumeRole → NeGD)         │  │ │    │
│  │  │  │  - SSM Session Manager Access           │  │ │    │
│  │  │  └──────────────────────────────────────────┘  │ │    │
│  │  │                                                  │ │    │
│  │  │  SG: No SSH, SSM Only, Egress: All Allowed     │ │    │
│  │  └──────────────────────────────────────────────────┘ │    │
│  └────────────────────────────────────────────────────────┘    │
│                                                                  │
│  IAM Role: sts:AssumeRole → arn:aws:iam::*:role/NeGD-*        │
└─────────────────────────────────────────────────────────────────┘

      ↓ Cross-Account AssumeRole ↓

┌─────────────────────────────────────────────────────────────────┐
│                     NeGD AWS Account                            │
│                                                                  │
│  Provisioning Box can assume NeGD roles and deploy              │
│  infrastructure using Terraform with full IAM capabilities      │
└─────────────────────────────────────────────────────────────────┘
```

## Requirements

### Minimum Instance Specs
- **Instance Type**: m6i or m7i family, minimum 4GB RAM (m6i.xlarge = 4 vCPU, 16GB RAM)
- **Storage**: 120GB gp3 (encrypted)
- **Region**: ap-south-1 (primary) or ap-south-2 (DR)

### Prerequisites
1. VPC with private subnets named `*-pri-*` (e.g., `vpc-pri-1a`, `vpc-pri-1b`)
2. S3 state bucket: `negd-tf-infra-state-prod` (already configured)
3. AWS account: hubble-dev (000000000000)
4. IAM permissions to create EC2, IAM roles, security groups

## Deployment

### 1. Configure Variables

Edit `vars/dev.tfvars` to customize for your environment:

```hcl
# Change these to your details
owner               = "owner@example.com"
owner_username      = "your_username"
instance_type       = "m6i.xlarge"        # or m7i.xlarge, m7i.2xlarge
root_volume_size_gb = 120
vault_version       = "1.17.0"
terraform_version   = "1.11.0"
```

### 2. Initialize Terraform

```bash
cd terraform/adhoc/provisioning-box

# Use SSO profile for hubble-dev account
aws2-wrap --profile hubble-dev terraform init \
  -backend-config=backends/dev.tfbackend

# Or if using temporary credentials
export AWS_ACCESS_KEY_ID="..."
export AWS_SECRET_ACCESS_KEY="..."
export AWS_SESSION_TOKEN="..."
terraform init -backend-config=backends/dev.tfbackend
```

### 3. Validate Configuration

```bash
# Check Terraform syntax
terraform validate

# Show what will be created
aws2-wrap --profile hubble-dev terraform plan -var-file=vars/dev.tfvars
```

### 4. Deploy

```bash
# Apply the configuration
aws2-wrap --profile hubble-dev terraform apply -var-file=vars/dev.tfvars

# Terraform will output the instance ID and SSM connection command
```

### 5. Connect to Instance

The deployment outputs an SSM Session Manager command:

```bash
# Option 1: Using the output
aws ssm start-session --target i-0xxxxxxxxxxxxx --region ap-south-1

# Option 2: Manual command with SSO profile
aws2-wrap --profile hubble-dev aws ssm start-session \
  --target i-0xxxxxxxxxxxxx \
  --region ap-south-1
```

### 6. Initialize Vault (First Time Only)

Once connected via SSM:

```bash
# Start Vault
sudo systemctl start vault

# Initialize Vault (generates unseal keys and root token)
vault operator init -key-shares=3 -key-threshold=2

# Output will show:
# Unseal Key 1: xxx
# Unseal Key 2: yyy
# Unseal Key 3: zzz
# Initial Root Token: s.xxxxx

# IMPORTANT: Save these securely in your password manager or Secrets Manager

# Unseal Vault (repeat 2 times - need 2 out of 3 keys)
vault operator unseal <unseal_key_1>
vault operator unseal <unseal_key_2>

# Login with root token
vault login s.xxxxx

# Enable KV secrets engine (if not already enabled)
vault secrets enable -path=negdev kv-v2

# Verify
vault status
vault kv list negdev/
```

### 7. Configure AWS Credentials

The provisioning box needs AWS credentials to assume the NeGD role.

**Option A: Store in AWS Secrets Manager** (recommended for production)

```bash
# On your local machine
aws secretsmanager create-secret \
  --name provisioning-box/aws-credentials \
  --secret-string '{
    "aws_access_key_id": "AKIA...",
    "aws_secret_access_key": "xxx..."
  }' \
  --region ap-south-1 \
  --profile hubble-dev
```

**Option B: Manual SSH Key Injection**

1. Generate SSH key locally (if you don't have one):
   ```bash
   ssh-keygen -t ed25519 -f ~/.ssh/provisioning-box-key -C "provisioning-box"
   ```

2. Create user data script to inject the key (not recommended for automation)

**Option C: Store in Vault**

Once Vault is initialized and running:

```bash
# SSH into provisioning box
vault kv put negdev/aws-credentials \
  access_key_id="AKIA..." \
  secret_access_key="xxx..." \
  region="ap-south-1"
```

### 8. Configure Cross-Account Access

The provisioning box needs permissions to assume NeGD roles. This is handled by the IAM policy in `main.tf`:

```hcl
{
  Sid    = "AssumeNEGDRole"
  Effect = "Allow"
  Action = ["sts:AssumeRole"]
  Resource = "arn:aws:iam::*:role/NeGD-*"
}
```

The NeGD account must have a trust relationship:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "AWS": "arn:aws:iam::000000000000:role/rfpb-provisioning-box-role"
      },
      "Action": "sts:AssumeRole"
    }
  ]
}
```

## File Structure

```
provisioning-box/
├── README.md                    # This file
├── main.tf                      # EC2, IAM, Security Groups
├── variables.tf                 # Input variables
├── locals.tf                    # Local values
├── data.tf                      # Data sources (VPC, Subnets, AMI)
├── versions.tf                  # Terraform and provider versions
├── user-data.sh                 # EC2 user-data script (provisioning)
│
├── backends/
│   └── dev.tfbackend            # S3 backend config (dev workspace)
│
└── vars/
    ├── dev.tfvars               # Development configuration
    ├── uat.tfvars               # UAT configuration
    └── prod.tfvars              # Production configuration
```

## Outputs

After successful deployment, `terraform output` will display:

```
provisioning_box_instance_id = "i-0xxxxxxxxxxxxx"
provisioning_box_private_ip = "10.75.x.x"
provisioning_box_role_arn = "arn:aws:iam::000000000000:role/rfpb-provisioning-box-role"
provisioning_box_ami_id = "ami-xxxxxxxx"
ssm_session_command = "aws ssm start-session --target i-0xxxxxxxxxxxxx --region ap-south-1"
```

## Post-Deployment Verification

```bash
# Connect via SSM
aws ssm start-session --target i-0xxxxxxxxxxxxx --region ap-south-1

# Inside the instance, verify all components
/opt/provisioning/scripts/show-versions.sh

# Check service status
systemctl status vault
systemctl is-active vault

# Test git
git --version

# Test terraform
terraform version

# Test aws cli
aws sts get-caller-identity

# Test assuming NeGD role
aws sts assume-role --role-arn arn:aws:iam::<NEGD_ACCOUNT>:role/NeGD-Provisioning \
  --role-session-name provisioning-box-session
```

## Troubleshooting

### "VPC not found" Error
```
Error: VPC with CIDR 10.75.0.0/16 not found

Solution: Check VPC CIDR in your AWS account matches 10.75.0.0/16
or update vpc_cidr variable.
```

### "Private subnets not found" Error
```
Error: No subnets found matching filter Name=*-pri-*

Solution: Ensure private subnets exist and are tagged with names containing '-pri-'
(e.g., vpc-pri-1a, vpc-pri-1b, vpc-pri-1c)
```

### "Vault service fails to start"
```bash
# Inside instance
sudo journalctl -u vault -n 50

# Check permissions
sudo ls -la /var/lib/vault
sudo ls -la /etc/vault

# Restart
sudo systemctl restart vault
```

### "Cannot assume NeGD role"
```bash
# Inside instance
aws sts assume-role --role-arn arn:aws:iam::NEGD_ACCOUNT:role/NeGD-Provisioning \
  --role-session-name test

# Check IAM policy allows sts:AssumeRole on NeGD-* roles
# Check NeGD account has trust relationship configured
```

## Scaling and Advanced Features

### Multiple Instances (High Availability)
Create multiple provisioning boxes in different availability zones:

```bash
# Edit vars/dev.tfvars to specify different subnets
aws2-wrap --profile hubble-dev terraform apply -var-file=vars/dev.tfvars

# Create another instance with different name
terraform workspace new provisioning-box-2
aws2-wrap --profile hubble-dev terraform apply -var-file=vars/dev.tfvars \
  -var 'env=dev-2'
```

### Custom VPC/Subnet
```bash
# Override VPC CIDR and subnet tags
aws2-wrap --profile hubble-dev terraform apply \
  -var-file=vars/dev.tfvars \
  -var 'vpc_cidr=10.100.0.0/16' \
  -var 'private_subnet_tags={ Name = "custom-pri-*" }'
```

### Update Instance Type
```bash
# Stop instance, change type, verify, restart
aws2-wrap --profile hubble-dev terraform apply \
  -var-file=vars/dev.tfvars \
  -var 'instance_type=m7i.2xlarge'
```

## Security Considerations

1. **No SSH Exposed** — Only SSM Session Manager access (AWS Identity authenticated)
2. **IMDSv2 Required** — Prevents SSRF-based metadata service attacks
3. **Encrypted EBS** — Root volume encrypted at rest (AES-256)
4. **Least Privilege IAM** — Only read Secrets Manager, S3, and AssumeRole permissions
5. **Vault in Development Mode** — File storage backend (not recommended for production)
6. **No Public IP** — Instance is private, no inbound internet routes

## Maintenance

### Backup Vault State
```bash
# SSH into instance
sudo tar -czf /backup/vault-state-$(date +%Y%m%d-%H%M%S).tar.gz \
  /var/lib/vault/data

# Download to local machine
scp -i key.pem ubuntu@instance:/backup/vault-state-*.tar.gz ./
```

### Update Terraform Version
```bash
# In provisioning box
tfenv list-remote
tfenv install 1.12.0
tfenv use 1.12.0
terraform version
```

### Patch System
```bash
# Inside instance
sudo apt-get update && sudo apt-get upgrade -y
sudo systemctl restart vault
```

### Destroy Infrastructure (Careful!)
```bash
# Remove state and instance
aws2-wrap --profile hubble-dev terraform destroy -var-file=vars/dev.tfvars

# Confirm with 'yes' when prompted
```

## Related Documentation

- [HashiCorp Vault Docs](https://www.vaultproject.io/docs)
- [Terraform AWS Provider](https://registry.terraform.io/providers/hashicorp/aws/latest)
- [AWS Systems Manager Session Manager](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html)
- [NeGD Provisioning Architecture](../../docs/architecture/provisioning.md)

## Support

For issues or questions:
1. Check the Troubleshooting section above
2. Review AWS CloudWatch Logs for the instance
3. Contact the DevOps team
