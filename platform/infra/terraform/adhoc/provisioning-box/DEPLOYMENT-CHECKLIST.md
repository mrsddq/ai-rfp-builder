# Provisioning Box Deployment Checklist

Use this checklist to ensure a complete and successful deployment.

---

## Pre-Deployment

- [ ] **AWS Credentials**: Verify SSO profile is configured
  ```bash
  aws2-wrap --profile hubble-dev aws sts get-caller-identity
  ```

- [ ] **Git**: Clone/pull latest code
  ```bash
  cd negd-rfpb-mlops-infra
  git pull origin master
  ```

- [ ] **Terraform**: Verify version >= 1.11
  ```bash
  terraform version
  ```

- [ ] **Read documentation**: Review `README.md` and deployment guide

- [ ] **VPC verification**: Confirm VPC and subnets exist
  ```bash
  aws ec2 describe-vpcs --filters "Name=cidr-block,Values=10.75.0.0/16" \
    --profile hubble-dev --region ap-south-1
  aws ec2 describe-subnets --query 'Subnets[*].[Tags[?Key==`Name`].Value[0], CidrBlock]' \
    --profile hubble-dev --region ap-south-1 --output table
  ```

- [ ] **IAM permissions**: Verify your IAM user/role can create EC2, IAM resources
  ```bash
  aws iam list-role-policies --role-name $(aws sts get-caller-identity --query Arn --output text | cut -d'/' -f2) \
    --profile hubble-dev
  ```

---

## Configuration

- [ ] **Edit tfvars file**: Update `vars/dev.tfvars`
  ```bash
  # Set these to your details:
  # owner = "your.email@example.com"
  # owner_username = "your_username"
  nano vars/dev.tfvars
  ```

- [ ] **Verify values**:
  - [ ] owner: Your email address (for tagging)
  - [ ] owner_username: Your Unix username (for home directory)
  - [ ] instance_type: m6i.xlarge or m7i.xlarge
  - [ ] root_volume_size_gb: 120 (as specified)
  - [ ] vault_version: 1.17.0 (or latest LTS)
  - [ ] terraform_version: 1.11.0 (or desired version)

- [ ] **Backend config**: Verify `backends/dev.tfbackend` is correct
  ```bash
  cat backends/dev.tfbackend
  # Should show:
  # bucket = negd-tf-infra-state-prod
  # key = terraform.tfstate
  # workspace_key_prefix = ...provisioning-box
  ```

---

## Terraform Initialization

- [ ] **Initialize Terraform workspace**
  ```bash
  aws2-wrap --profile hubble-dev terraform init \
    -backend-config=backends/dev.tfbackend \
    -upgrade
  ```

  **Expected output**: `Terraform has been successfully configured!`

- [ ] **Verify initialization**
  ```bash
  terraform validate
  # Expected: Success! No errors.
  ```

- [ ] **Check formatting** (optional but good practice)
  ```bash
  terraform fmt -check
  # If needed: terraform fmt -recursive
  ```

---

## Plan Review

- [ ] **Generate plan**
  ```bash
  aws2-wrap --profile hubble-dev terraform plan \
    -var-file=vars/dev.tfvars \
    -out=tfplan-dev > plan-output.txt 2>&1
  ```

- [ ] **Review plan output**
  ```bash
  grep -E "Plan:|aws_|No changes" plan-output.txt
  ```

- [ ] **Verify planned resources** (should see approximately):
  - [ ] 1 EC2 instance
  - [ ] 1 IAM role
  - [ ] 1 IAM instance profile
  - [ ] 3 IAM policy attachments
  - [ ] 1 Security group
  - [ ] 3-4 Security group rules

- [ ] **Estimated time**: Plan should take 30-60 seconds

- [ ] **No errors**: Check for any warnings or errors
  ```bash
  grep -i "error\|warning" plan-output.txt
  ```

---

## Deployment

- [ ] **Backup state** (if re-deploying)
  ```bash
  cp terraform.tfstate terraform.tfstate.backup.$(date +%Y%m%d-%H%M%S)
  ```

- [ ] **Apply configuration**
  ```bash
  aws2-wrap --profile hubble-dev terraform apply tfplan-dev
  # Or with auto-approve (less safe):
  # aws2-wrap --profile hubble-dev terraform apply -var-file=vars/dev.tfvars -auto-approve
  ```

- [ ] **Monitor deployment**:
  - [ ] Should complete within 3-5 minutes
  - [ ] Watch for any error messages
  - [ ] No resource conflicts

- [ ] **Verify completion**
  ```bash
  echo $?  # Should be 0 (success)
  ```

- [ ] **Capture outputs**
  ```bash
  aws2-wrap --profile hubble-dev terraform output -json > outputs.json
  cat outputs.json
  ```

  **Key outputs to note**:
  - [ ] `provisioning_box_instance_id`: Instance ID (e.g., i-0xxxxxxxxx)
  - [ ] `provisioning_box_private_ip`: Private IP (e.g., 10.75.x.x)
  - [ ] `provisioning_box_role_arn`: IAM role ARN
  - [ ] `ssm_session_command`: Ready-to-use SSM command

---

## Post-Deployment Verification

- [ ] **Instance is running**
  ```bash
  INSTANCE_ID=$(aws2-wrap --profile hubble-dev terraform output -raw provisioning_box_instance_id)
  aws ec2 describe-instances --instance-ids $INSTANCE_ID \
    --profile hubble-dev --region ap-south-1 \
    --query 'Reservations[0].Instances[0].State.Name'
  # Should output: running
  ```

- [ ] **Instance is accessible via SSM**
  ```bash
  aws ssm start-session --target $INSTANCE_ID --region ap-south-1 --profile hubble-dev
  # Should connect successfully
  echo "Connected via SSM ✓"
  exit
  ```

- [ ] **Provisioning script completed**
  ```bash
  aws ssm start-session --target $INSTANCE_ID --region ap-south-1
  # Inside the instance:
  tail -20 /var/log/provisioning-box-setup.log
  # Should show: "[date] ========== PROVISIONING COMPLETE =========="
  ```

- [ ] **Check installed components**
  ```bash
  # Inside provisioning box (via SSM):
  /opt/provisioning/scripts/show-versions.sh

  # Should show:
  # Vault: Vault v1.17.0
  # Terraform: Terraform v1.11.0
  # Tfenv: tfenv 3.x.x
  # Git: git version 2.x.x
  # AWS CLI: aws-cli/2.x.x
  ```

- [ ] **Verify Vault installation**
  ```bash
  # Inside provisioning box:
  vault version
  systemctl status vault
  # May show "inactive" or "active" - both are OK at this point
  ```

- [ ] **Verify Terraform installation**
  ```bash
  # Inside provisioning box:
  terraform version
  tfenv list
  ```

- [ ] **Verify AWS CLI access**
  ```bash
  # Inside provisioning box:
  aws sts get-caller-identity
  # Should show: hubble-dev account (000000000000)
  ```

- [ ] **Verify security group**
  ```bash
  # On local machine:
  SG_ID=$(aws2-wrap --profile hubble-dev terraform output -raw provisioning_box_security_group_id)
  aws ec2 describe-security-groups --group-ids $SG_ID \
    --profile hubble-dev --query 'SecurityGroups[0].IpPermissions'
  # Should show minimal ingress (DNS, HTTPS, no SSH)
  ```

- [ ] **Verify IAM role**
  ```bash
  # On local machine:
  ROLE_ARN=$(aws2-wrap --profile hubble-dev terraform output -raw provisioning_box_role_arn)
  ROLE_NAME=${ROLE_ARN##*/}
  aws iam list-role-policies --role-name $ROLE_NAME --profile hubble-dev
  # Should list: AmazonSSMManagedInstanceCore, etc.
  ```

- [ ] **Verify EBS encryption**
  ```bash
  # On local machine:
  INSTANCE_ID=$(aws2-wrap --profile hubble-dev terraform output -raw provisioning_box_instance_id)
  aws ec2 describe-instances --instance-ids $INSTANCE_ID \
    --profile hubble-dev --query 'Reservations[0].Instances[0].BlockDeviceMappings[0].Ebs'
  # Should show: Encrypted: true
  ```

- [ ] **Verify IMDSv2 enforcement**
  ```bash
  # Inside provisioning box:
  curl -s http://169.254.169.254/latest/meta-data/iam/security-credentials/ \
    -H "X-aws-ec2-metadata-token: token" \
    -X GET 2>&1 | head -1
  # Should either work (IMDSv2 enabled) or show "401 Unauthorized" (good!)
  ```

---

## Vault Initialization

- [ ] **Start Vault service**
  ```bash
  # Inside provisioning box (via SSM):
  sudo systemctl start vault
  sleep 2
  sudo systemctl status vault
  # Should show: active (running)
  ```

- [ ] **Initialize Vault**
  ```bash
  vault operator init -key-shares=3 -key-threshold=2
  ```

  **Output will show**:
  ```
  Unseal Key 1: xxxxx
  Unseal Key 2: yyyyy
  Unseal Key 3: zzzzz
  Initial Root Token: s.xxxxx
  ```

- [ ] **⚠️ SAVE UNSEAL KEYS AND ROOT TOKEN SECURELY**
  - [ ] Copy to password manager (1Password, LastPass, etc.)
  - [ ] Or store in AWS Secrets Manager
  - [ ] Or print and store in secure physical location
  - [ ] **Never commit to git or email**

- [ ] **Unseal Vault**
  ```bash
  # Inside provisioning box:
  vault operator unseal <KEY_1>
  vault operator unseal <KEY_2>
  # (Need 2 out of 3 keys)

  vault status
  # Should show: Sealed: false
  ```

- [ ] **Login with root token**
  ```bash
  vault login s.xxxxx

  vault status
  # Should show: Auth Method: token
  ```

- [ ] **Create KV secrets engine**
  ```bash
  vault secrets enable -path=negdev kv-v2
  ```

- [ ] **Store test secret**
  ```bash
  vault kv put negdev/test key="test-value"
  vault kv get negdev/test
  # Should retrieve the value
  ```

---

## AWS Credentials Setup

- [ ] **Choose credential storage method**:
  - [ ] Option A: AWS Secrets Manager (recommended)
  - [ ] Option B: Vault KV secrets
  - [ ] Option C: Manual ~/.aws/credentials (less secure)

- [ ] **Option A: Store in Secrets Manager**
  ```bash
  # On local machine:
  aws secretsmanager create-secret \
    --name provisioning-box/aws-credentials \
    --secret-string '{
      "access_key_id": "AKIA...",
      "secret_access_key": "xxx...",
      "region": "ap-south-1"
    }' \
    --profile hubble-dev \
    --region ap-south-1
  ```

- [ ] **Option B: Store in Vault**
  ```bash
  # Inside provisioning box:
  vault kv put negdev/aws/hubble-dev \
    access_key_id="AKIA..." \
    secret_access_key="xxx..." \
    region="ap-south-1"
  ```

- [ ] **Option C: Manual credentials**
  ```bash
  # Inside provisioning box:
  cat > ~/.aws/credentials <<EOF
  [default]
  aws_access_key_id = AKIA...
  aws_secret_access_key = xxx...
  region = ap-south-1
  EOF

  chmod 600 ~/.aws/credentials
  ```

- [ ] **Test NeGD account access**
  ```bash
  # Inside provisioning box:
  aws sts assume-role \
    --role-arn arn:aws:iam::NEGD_ACCOUNT:role/NeGD-Provisioning \
    --role-session-name test-session
  # Should return temporary credentials for NeGD account
  ```

---

## Post-Deployment Cleanup

- [ ] **Remove plan file**
  ```bash
  rm -f tfplan-dev
  ```

- [ ] **Commit configuration to git** (if appropriate)
  ```bash
  cd ../..  # Go to repo root
  git add terraform/adhoc/provisioning-box/
  git commit -m "RFPB-XXX: Add provisioning-box Terraform module"
  git push origin feature/provisioning-box-setup
  ```

- [ ] **Document in team wiki/confluence**:
  - [ ] Instance ID
  - [ ] Private IP
  - [ ] Vault initialization status
  - [ ] Contact person

- [ ] **Set up monitoring**
  - [ ] CloudWatch alarms for instance state
  - [ ] Log group subscriptions
  - [ ] SNS notifications

- [ ] **Backup Vault configuration**
  ```bash
  # Inside provisioning box:
  sudo tar -czf /backup/vault-initial-$(date +%Y%m%d).tar.gz \
    /var/lib/vault/data /etc/vault/

  # Download to local machine
  scp -via-ssm:/backup/vault-initial-*.tar.gz ./
  ```

---

## Troubleshooting During Deployment

**If Terraform init fails:**
```bash
rm -rf .terraform .terraform.lock.hcl
aws2-wrap --profile hubble-dev terraform init \
  -backend-config=backends/dev.tfbackend \
  -upgrade
```

**If plan shows unexpected changes:**
```bash
aws2-wrap --profile hubble-dev terraform plan -var-file=vars/dev.tfvars -json | jq '.resource_changes[] | select(.change.actions[0] != "no-op")'
```

**If apply fails partway:**
```bash
# Check state
terraform state list

# Refresh state
aws2-wrap --profile hubble-dev terraform refresh -var-file=vars/dev.tfvars

# Retry apply
aws2-wrap --profile hubble-dev terraform apply -var-file=vars/dev.tfvars
```

---

## Sign-Off

- [ ] **Deployment completed successfully**
- [ ] **All components verified**
- [ ] **Vault initialized and tested**
- [ ] **Documentation updated**
- [ ] **Team notified of deployment**

**Deployed by:** _________________
**Date:** _________________
**Instance ID:** _________________
**Notes:**
```
[Add any special notes here]
```

---

## Next Steps

1. **Configure NeGD account**:
   - [ ] Create IAM role in NeGD account
   - [ ] Set up trust relationship
   - [ ] Document assume-role policy

2. **Set up Terraform workspaces**:
   - [ ] Initialize Terraform for NeGD infrastructure
   - [ ] Configure state backend
   - [ ] Test provisioning from provisioning box

3. **Set up Vault for NeGD**:
   - [ ] Create auth methods for NeGD account
   - [ ] Set up dynamic credentials
   - [ ] Configure audit logging

4. **Integration testing**:
   - [ ] Test end-to-end provisioning workflow
   - [ ] Verify NeGD infrastructure deployment
   - [ ] Document procedures

---

**Checklist Version:** 1.0
**Last Updated:** 2025-09-07
