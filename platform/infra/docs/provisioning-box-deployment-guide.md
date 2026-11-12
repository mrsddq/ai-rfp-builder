# Provisioning Box Deployment Guide

**Project:** NeGD RFP Builder
**Component:** EC2 Provisioning Box
**Account:** hubble-dev (000000000000)
**Region:** ap-south-1
**Deployed:** Terraform module at `terraform/adhoc/provisioning-box/`

---

## 🎯 Overview

The provisioning box is a dedicated EC2 instance deployed in the hubble-dev AWS account that serves as the central point for provisioning and managing NeGD RFP Builder infrastructure.

### What's Inside?

- **HashiCorp Vault 1.17.0** — Secrets management for NeGD AWS credentials
- **Terraform 1.11.0** — Infrastructure-as-Code deployment tool (managed via tfenv)
- **tfenv** — Terraform version manager for easy version switching
- **Git** — Version control and repository management
- **AWS CLI 2** — AWS account operations and automation
- **Python 3 + boto3** — AWS SDK for custom provisioning scripts

### System Specs

| Specification | Value |
|---|---|
| **Instance Type** | m6i.xlarge (4 vCPU, 16 GB RAM) |
| **Storage** | 120 GB gp3 (encrypted at rest) |
| **Operating System** | Ubuntu 22.04 LTS |
| **Network** | Private subnet (no public IP) |
| **Access Method** | AWS SSM Session Manager (no SSH keys) |
| **Monitoring** | CloudWatch detailed monitoring enabled |
| **IAM Role** | Can assume NeGD account roles for provisioning |

---

## 🚀 Quick Start

### Prerequisites

1. **AWS CLI** configured with `hubble-dev` SSO profile:
   ```bash
   aws2-wrap --profile hubble-dev aws sts get-caller-identity
   ```

2. **Terraform 1.11+** installed locally:
   ```bash
   terraform version
   ```

3. **Access to the git repository** with credentials configured

### Step 1: Customize Configuration

Edit `terraform/adhoc/provisioning-box/vars/dev.tfvars`:

```hcl
# CUSTOMIZE THESE:
owner               = "owner@example.com"
owner_username      = "your_unix_username"

# Optional customizations:
instance_type       = "m6i.xlarge"        # or m7i.xlarge
root_volume_size_gb = 120
vault_version       = "1.17.0"
terraform_version   = "1.11.0"
```

### Step 2: Deploy

```bash
# Navigate to the module
cd terraform/adhoc/provisioning-box

# Initialize Terraform (one-time)
aws2-wrap --profile hubble-dev terraform init \
  -backend-config=backends/dev.tfbackend

# Preview changes
aws2-wrap --profile hubble-dev terraform plan -var-file=vars/dev.tfvars

# Apply configuration
aws2-wrap --profile hubble-dev terraform apply -var-file=vars/dev.tfvars
```

Terraform will output:
- ✅ Instance ID
- ✅ Private IP address
- ✅ SSM connection command

### Step 3: Connect to Instance

```bash
# Method 1: Using Terraform output
aws ssm start-session --target $(cd terraform/adhoc/provisioning-box && \
  aws2-wrap --profile hubble-dev terraform output -raw provisioning_box_instance_id) \
  --region ap-south-1

# Method 2: Using the instance ID directly (from terraform output)
aws ssm start-session --target i-0xxxxxxxxx --region ap-south-1
```

### Step 4: Initialize Vault (First Time Only)

Once connected via SSM:

```bash
# Start Vault service
sudo systemctl start vault

# Initialize Vault
vault operator init -key-shares=3 -key-threshold=2

# The output will show:
# Unseal Key 1: xxxxxx
# Unseal Key 2: yyyyyy
# Unseal Key 3: zzzzzz
# Initial Root Token: s.xxxxx

# ⚠️ SAVE THESE SECURELY — they are needed to unseal Vault
```

Store the unseal keys and root token securely:
- Use your password manager (1Password, LastPass, Vault, etc.)
- Or store in AWS Secrets Manager

### Step 5: Unseal Vault

```bash
# Unseal with key 1
vault operator unseal <KEY_1>

# Unseal with key 2 (need 2 out of 3)
vault operator unseal <KEY_2>

# Login with root token
vault login s.xxxxx

# Verify status
vault status
```

### Step 6: Configure AWS Credentials

The provisioning box needs AWS credentials to assume the NeGD role.

#### Option A: Using Vault (Recommended)

```bash
# Inside the provisioning box (via SSM)

# Store AWS credentials in Vault
vault kv put negdev/aws/credentials \
  access_key_id="AKIA..." \
  secret_access_key="xxx..." \
  region="ap-south-1"

# Store NeGD assume-role information
vault kv put negdev/aws/roles \
  iam_role_arn="arn:aws:iam::NEGD_ACCOUNT:role/NeGD-Provisioning" \
  external_id="optional-external-id"

# List what's stored
vault kv list negdev/
vault kv list negdev/aws/
```

#### Option B: Using AWS Credentials File

```bash
# On your local machine, create credentials file
cat > credentials.txt <<EOF
[default]
aws_access_key_id = AKIA...
aws_secret_access_key = xxx...
EOF

# Copy into provisioning box (via SSM + S3)
# 1. Upload to S3
aws s3 cp credentials.txt s3://negd-tf-infra-state-prod/provisioning-box/

# 2. Inside provisioning box
aws s3 cp s3://negd-tf-infra-state-prod/provisioning-box/credentials.txt ~/.aws/credentials
chmod 600 ~/.aws/credentials
rm credentials.txt  # Delete from S3

# 3. Verify
aws sts get-caller-identity
```

#### Option C: Using Web Identity Federation (SSO)

```bash
# Inside provisioning box
aws2-wrap --profile hubble-dev aws sts get-caller-identity

# Or configure IAM role chaining (Advanced)
```

---

## 🔧 Common Operations

### List Running Instances

```bash
cd terraform/adhoc/provisioning-box
aws2-wrap --profile hubble-dev terraform output
```

### Connect via SSH (via SSM Port Forwarding)

```bash
# In terminal 1: Create SSH tunnel
aws ssm start-session --target i-0xxxxxxxxx \
  --document-name AWS-StartPortForwardingSession \
  --parameters "portNumber=22,localPortNumber=2222"

# In terminal 2: SSH through tunnel
ssh -i ~/.ssh/provisioning-box-key \
    -o StrictHostKeyChecking=no \
    -p 2222 \
    ubuntu@localhost
```

### View Setup Logs

```bash
# Inside provisioning box (via SSM)
tail -f /var/log/provisioning-box-setup.log

# Or from outside
aws ssm start-session --target i-0xxxxxxxxx \
  --document-name AWS-RunShellScript \
  --parameters "command=['tail -f /var/log/provisioning-box-setup.log']"
```

### Check System Status

```bash
# Inside provisioning box
/opt/provisioning/scripts/show-versions.sh

# Check Vault service
systemctl status vault

# Check disk usage
df -h /dev/nvme0n1p1

# Check memory
free -h
```

### Restart Services

```bash
# Restart Vault
sudo systemctl restart vault

# Check if it's running
sudo systemctl is-active vault
```

### Update Terraform Version

```bash
# Inside provisioning box
tfenv list-remote              # Show available versions
tfenv install 1.12.0           # Install new version
tfenv use 1.12.0               # Switch to it
tfenv global 1.12.0            # Set as default
```

---

## 🔐 Security Considerations

### Access Control

- ✅ **No SSH exposed** — Only SSM Session Manager (AWS-authenticated)
- ✅ **IMDSv2 enforced** — Prevents SSRF-based metadata attacks
- ✅ **Encrypted EBS** — AES-256 at rest
- ✅ **Least-privilege IAM** — Only what's needed to provision

### Network Security

- ✅ **Private subnet** — No public IP, no internet access
- ✅ **Security group** — Minimal ingress (DNS, HTTPS for package managers)
- ✅ **Egress to all** — Needed for downloading packages and reaching AWS APIs

### Secrets Management

- ⚠️ **Vault in dev mode** — File storage backend (use proper HA cluster for production)
- ⚠️ **Keep unseal keys safe** — Store in password manager or offline storage
- ⚠️ **Root token is powerful** — Use short-lived token generation for day-to-day operations

### Vault Best Practices

```bash
# Create a limited-use token (instead of using root token)
vault token create -ttl=1h -policies=provisioning

# Enable audit logging
vault audit enable file file_path=/var/lib/vault/audit.log

# Rotate root token periodically
vault token renew -increment=8h
```

---

## 🐛 Troubleshooting

### Issue: "VPC with CIDR 10.75.0.0/16 not found"

**Solution:** Verify VPC exists in hubble-dev account
```bash
aws ec2 describe-vpcs --filters "Name=cidr-block,Values=10.75.0.0/16" \
  --profile hubble-dev --region ap-south-1
```

If not found, update `vpc_cidr` in `vars/dev.tfvars`

### Issue: "No private subnets found matching filter Name=*-pri-*"

**Solution:** Check subnet naming
```bash
aws ec2 describe-subnets --filters "Name=vpc-id,Values=vpc-xxx" \
  --profile hubble-dev --region ap-south-1 --query 'Subnets[*].Tags[?Key==`Name`].Value'
```

Ensure subnets have names with `-pri-` pattern, or update `private_subnet_tags` variable

### Issue: "Vault fails to start"

**Solution:** Check logs and permissions
```bash
# Inside provisioning box
sudo journalctl -u vault -n 100
sudo systemctl status vault

# Check file permissions
ls -la /var/lib/vault/
ls -la /etc/vault/vault.hcl

# Try manual start
sudo /opt/vault/bin/vault server -config=/etc/vault/vault.hcl
```

### Issue: "Cannot assume NeGD role"

**Solution:** Verify IAM configuration
```bash
# Inside provisioning box
aws sts get-caller-identity    # Should show hubble-dev account

# Test assume-role
aws sts assume-role \
  --role-arn arn:aws:iam::NEGD_ACCOUNT:role/NeGD-Provisioning \
  --role-session-name test-session

# If error, check:
# 1. NeGD account trust relationship (should trust hubble-dev role)
# 2. hubble-dev IAM policy (should allow sts:AssumeRole)
```

### Issue: "Cannot connect via SSM"

**Solution:** Verify SSM prerequisites
```bash
# On local machine
aws ssm describe-instance-information --profile hubble-dev --region ap-south-1

# Check Systems Manager agent on instance
sudo systemctl status amazon-ssm-agent

# Check IAM policy (should include AmazonSSMManagedInstanceCore)
aws iam get-role-policy --role-name rfpb-provisioning-box-role \
  --policy-name AmazonSSMManagedInstanceCore --profile hubble-dev
```

---

## 📋 Maintenance

### Daily Operations

```bash
# Check if Vault is running
vault status

# Rotate AWS credentials regularly (every 90 days)
vault kv put negdev/aws/credentials access_key_id="AKIA..." secret_access_key="..."

# Backup Vault data
sudo tar -czf /backup/vault-$(date +%Y%m%d).tar.gz /var/lib/vault/data
```

### Monthly Tasks

- [ ] Review CloudWatch logs for errors
- [ ] Update system packages: `sudo apt-get update && sudo apt-get upgrade -y`
- [ ] Review IAM policy for least-privilege compliance
- [ ] Test backup restore procedures

### Quarterly Tasks

- [ ] Update Terraform version: `tfenv install <new-version> && tfenv use <new-version>`
- [ ] Update Vault version (if needed)
- [ ] Rotate root token in Vault
- [ ] Review and audit Vault audit logs

### Annual Tasks

- [ ] Review security configuration
- [ ] Test disaster recovery procedures
- [ ] Review cost optimization opportunities

---

## 🗑️ Cleanup

### Destroy Infrastructure

⚠️ **WARNING:** This will permanently delete the EC2 instance and all data!

```bash
cd terraform/adhoc/provisioning-box

# Backup Vault data first
aws ssm start-session --target i-0xxxxxxxxx
sudo tar -czf /tmp/vault-backup.tar.gz /var/lib/vault/data
# Download backup locally

# Then destroy
aws2-wrap --profile hubble-dev terraform destroy -var-file=vars/dev.tfvars

# Confirm when prompted
```

---

## 📚 Related Documentation

- **Terraform Module:** `terraform/adhoc/provisioning-box/README.md`
- **HashiCorp Vault:** https://www.vaultproject.io/docs
- **AWS SSM Session Manager:** https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html
- **NeGD Architecture:** `docs/architecture/`

---

## 📞 Support

For issues or questions:
1. Check this guide's Troubleshooting section
2. Review CloudWatch logs: `aws logs tail /aws/ec2/ssm-session`
3. Check Vault logs: `/var/log/provisioning-box-setup.log`
4. Contact DevOps team: owner@example.com

---

**Last Updated:** 2025-09-07
**Version:** 1.0
**Author:** NeGD Infrastructure Team
