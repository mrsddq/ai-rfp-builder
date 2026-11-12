# Provisioning Box - Quick Start (5 Minutes)

**Fastest way to deploy a provisioning box in hubble-dev account.**

## 1. Configure

```bash
cd terraform/adhoc/provisioning-box

# Edit configuration for your user
nano vars/dev.tfvars
# Change: owner, owner_username
```

## 2. Deploy

```bash
# Initialize
aws2-wrap --profile hubble-dev terraform init \
  -backend-config=backends/dev.tfbackend

# Plan (review what will be created)
aws2-wrap --profile hubble-dev terraform plan -var-file=vars/dev.tfvars

# Apply (create the instance)
aws2-wrap --profile hubble-dev terraform apply -var-file=vars/dev.tfvars
```

**Wait 3-5 minutes for instance to launch and provisioning to complete.**

## 3. Connect

```bash
# Get instance ID
INSTANCE_ID=$(aws2-wrap --profile hubble-dev terraform output -raw provisioning_box_instance_id)

# Connect via SSM
aws ssm start-session --target $INSTANCE_ID --region ap-south-1
```

## 4. Initialize Vault (First Time)

**Inside the provisioning box (via SSM):**

```bash
# Start Vault
sudo systemctl start vault

# Initialize
vault operator init -key-shares=3 -key-threshold=2

# ⚠️ SAVE the 3 unseal keys and root token!

# Unseal (need 2 keys)
vault operator unseal <KEY_1>
vault operator unseal <KEY_2>

# Login
vault login <ROOT_TOKEN>

# Verify
vault status
```

## 5. Setup AWS Credentials

**Inside the provisioning box:**

```bash
# Option 1: Create credentials file
mkdir -p ~/.aws
cat > ~/.aws/credentials <<EOF
[default]
aws_access_key_id = AKIA...
aws_secret_access_key = xxx...
EOF

# Option 2: Store in Vault
vault kv put negdev/aws/creds \
  access_key_id="AKIA..." \
  secret_access_key="xxx..."
```

## 6. Verify

**Inside the provisioning box:**

```bash
# Check all components
/opt/provisioning/scripts/show-versions.sh

# Test AWS access
aws sts get-caller-identity

# Test Terraform
terraform version

# Test Vault
vault status
```

---

## Done! ✅

Your provisioning box is ready to use.

### What's Installed?

- ✅ **Vault 1.17.0** — Secrets management
- ✅ **Terraform 1.11.0** — Infrastructure-as-Code (via tfenv)
- ✅ **Git** — Version control
- ✅ **AWS CLI** — AWS operations
- ✅ **Python 3 + boto3** — Cloud automation

### Next Steps

1. **Assume NeGD role:**
   ```bash
   aws sts assume-role --role-arn arn:aws:iam::NEGD_ACCOUNT:role/NeGD-Provisioning \
     --role-session-name provisioning
   ```

2. **Test infrastructure provisioning:**
   ```bash
   cd ~/negd-infrastructure  # Or wherever your IaC lives
   terraform init
   terraform plan
   ```

3. **Configure NeGD access:**
   - Set up cross-account role trust (NeGD account must trust hubble-dev provisioning box role)
   - Store credentials in Vault or Secrets Manager

---

## Common Commands

```bash
# SSH into provisioning box
aws ssm start-session --target i-0xxxxxxxxx --region ap-south-1

# View Terraform outputs
aws2-wrap --profile hubble-dev terraform output

# Check Vault status
aws ssm start-session --target i-0xxxxxxxxx
vault status

# View setup logs
aws ssm start-session --target i-0xxxxxxxxx
tail -f /var/log/provisioning-box-setup.log
```

---

## Troubleshooting

| Issue | Solution |
|-------|----------|
| **"VPC not found"** | Update `vpc_cidr` in `vars/dev.tfvars` |
| **"Subnets not found"** | Ensure subnets exist with names containing `-pri-` |
| **"Cannot connect via SSM"** | Check instance is running: `aws ec2 describe-instances --instance-ids i-xxx --profile hubble-dev` |
| **"Vault won't start"** | Check logs: `sudo journalctl -u vault -n 50` |

---

## Full Documentation

For detailed setup, troubleshooting, and operations:
- **README.md** — Complete module documentation
- **DEPLOYMENT-CHECKLIST.md** — Step-by-step verification
- **../../docs/provisioning-box-deployment-guide.md** — Comprehensive guide

---

**Need help?** Check the README.md or deployment guide for detailed information.
