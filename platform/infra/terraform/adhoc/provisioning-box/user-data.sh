#!/bin/bash
# Provisioning box user-data script
# Installs: HashiCorp Vault, Terraform (via tfenv), Git, and other provisioning utilities
# Target: Ubuntu 22.04 LTS or 24.04
# User: $${OWNER_USERNAME}

set -euo pipefail

# Logging setup
exec > >(tee -a /var/log/provisioning-box-setup.log)
exec 2>&1

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Starting provisioning box setup..."

# ============================================================================
# SYSTEM UPDATES AND BASE PACKAGES
# ============================================================================

apt-get update -qq
apt-get upgrade -y -qq

# Essential build tools, development headers, and utilities
apt-get install -y -qq \
  build-essential \
  curl \
  wget \
  git \
  gnupg \
  lsb-release \
  ca-certificates \
  openssl \
  openssh-server \
  openssh-client \
  unzip \
  jq \
  vim \
  htop \
  net-tools \
  dnsutils \
  telnet \
  tmux \
  zsh \
  tree \
  python3-pip \
  python3-dev \
  python3-venv \
  pkg-config \
  libssl-dev \
  libffi-dev

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Base packages installed"

# Install AWS CLI v2 via pip (awscli apt package is deprecated)
pip3 install --quiet awscli
echo "[$(date +'%Y-%m-%d %H:%M:%S')] AWS CLI installed"

# ============================================================================
# CREATE PROVISIONING USER (if not already root)
# ============================================================================

OWNER_USERNAME="$${OWNER_USERNAME}"
if [ -n "$OWNER_USERNAME" ] && [ "$OWNER_USERNAME" != "root" ]; then
  if ! id "$OWNER_USERNAME" &>/dev/null; then
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] Creating user: $OWNER_USERNAME"
    useradd -m -s /bin/bash "$OWNER_USERNAME"
    usermod -aG sudo "$OWNER_USERNAME"
    echo "$OWNER_USERNAME ALL=(ALL) NOPASSWD:ALL" >> /etc/sudoers.d/provisioning-box
  fi
else
  OWNER_USERNAME="ubuntu"
fi

# Ensure home directory exists
HOME_DIR="/home/$OWNER_USERNAME"
if [ ! -d "$HOME_DIR" ]; then
  mkdir -p "$HOME_DIR"
  chown -R "$OWNER_USERNAME:$OWNER_USERNAME" "$HOME_DIR"
fi

echo "[$(date +'%Y-%m-%d %H:%M:%S')] User setup complete: $OWNER_USERNAME"

# ============================================================================
# HASHICORP VAULT INSTALLATION
# ============================================================================

VAULT_VERSION="$${VAULT_VERSION:-1.17.0}"
VAULT_BINARY_URL="https://releases.hashicorp.com/vault/$${VAULT_VERSION}/vault_$${VAULT_VERSION}_linux_amd64.zip"
VAULT_USER="vault"
VAULT_GROUP="vault"

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Installing Vault v$VAULT_VERSION..."

# Create vault user if not exists
if ! id "$VAULT_USER" &>/dev/null; then
  useradd --system --home /var/lib/vault --shell /bin/false "$VAULT_USER"
fi

# Download and install Vault
mkdir -p /opt/vault/bin
cd /opt/vault/bin
curl -fsSL "$VAULT_BINARY_URL" -o vault.zip
unzip -o vault.zip
rm -f vault.zip

# Set capabilities for IPC_LOCK (mlock) - allows Vault to keep secrets in memory
setcap cap_ipc_lock=+ep /opt/vault/bin/vault || true

# Create symlink
ln -sf /opt/vault/bin/vault /usr/local/bin/vault

# Verify installation
vault version

# Create Vault directories with proper permissions
mkdir -p /etc/vault
mkdir -p /var/lib/vault
chown -R "$VAULT_USER:$VAULT_GROUP" /etc/vault /var/lib/vault
chmod 750 /etc/vault /var/lib/vault

# Create basic Vault configuration (development mode for provisioning box)
cat > /etc/vault/vault.hcl <<'VAULT_CONFIG'
# Vault Configuration for Provisioning Box (Development)
storage "file" {
  path = "/var/lib/vault/data"
}

listener "tcp" {
  address       = "127.0.0.1:8200"
  tls_disable   = 1
}

ui = true
disable_mlock = false
VAULT_CONFIG

chown "$VAULT_USER:$VAULT_GROUP" /etc/vault/vault.hcl
chmod 640 /etc/vault/vault.hcl

# Create systemd service for Vault
cat > /etc/systemd/system/vault.service <<'VAULT_SERVICE'
[Unit]
Description=HashiCorp Vault
Documentation=https://www.vaultproject.io/docs/
Requires=network-online.target
After=network-online.target
ConditionFileNotEmpty=/etc/vault/vault.hcl

[Service]
Type=notify
ExecStart=/opt/vault/bin/vault server -config=/etc/vault/vault.hcl
ExecReload=/bin/kill -HUP $MAINPID
KillMode=process
Restart=on-failure
RestartSec=5
StandardOutput=journal
StandardError=journal
SyslogIdentifier=vault
User=vault
Group=vault
ProtectSystem=full
ProtectHome=yes
NoNewPrivileges=yes
PrivateTmp=yes

[Install]
WantedBy=multi-user.target
VAULT_SERVICE

systemctl daemon-reload
systemctl enable vault

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Vault installation complete (service registered but not started)"

# ============================================================================
# TFENV AND TERRAFORM INSTALLATION
# ============================================================================

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Installing tfenv and Terraform..."

# Install tfenv in /opt/tfenv
mkdir -p /opt/tfenv
git clone --depth=1 https://github.com/tfutils/tfenv.git /opt/tfenv

# Create symlinks for tfenv and terraform
ln -sf /opt/tfenv/bin/tfenv /usr/local/bin/tfenv
ln -sf /opt/tfenv/bin/terraform /usr/local/bin/terraform

# Add tfenv to PATH for login shells
mkdir -p /usr/local/etc/profile.d
cat > /usr/local/etc/profile.d/tfenv.sh <<'TFENV_PROFILE'
export PATH="/opt/tfenv/bin:$${PATH}"
TFENV_PROFILE

# Install initial Terraform version
TERRAFORM_VERSION="$${TERRAFORM_VERSION:-1.11.0}"
echo "[$(date +'%Y-%m-%d %H:%M:%S')] Installing Terraform v$TERRAFORM_VERSION..."
TFENV_AUTO_INSTALL=true /opt/tfenv/bin/tfenv install "$TERRAFORM_VERSION"
TFENV_AUTO_INSTALL=true /opt/tfenv/bin/tfenv use "$TERRAFORM_VERSION"

# Verify installation
terraform version

echo "[$(date +'%Y-%m-%d %H:%M:%S')] tfenv and Terraform installation complete"

# ============================================================================
# GIT CONFIGURATION
# ============================================================================

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Configuring Git..."

# Global git config (system-wide for provisioning)
git config --global core.editor "vim"
git config --global init.defaultBranch "main"
git config --global advice.detachedHead false

# SSH configuration for git over SSH (private key expected to be injected)
mkdir -p "$HOME_DIR/.ssh"
chmod 700 "$HOME_DIR/.ssh"
chown -R "$OWNER_USERNAME:$OWNER_USERNAME" "$HOME_DIR/.ssh"

# SSH config for common git hosts (with retry and timeout)
cat > "$HOME_DIR/.ssh/config" <<'SSH_CONFIG'
Host github.com
  HostName github.com
  User git
  IdentityFile ~/.ssh/id_rsa
  StrictHostKeyChecking no
  UserKnownHostsFile ~/.ssh/known_hosts
  ConnectTimeout 10
  ServerAliveInterval 60
  ServerAliveCountMax 5

Host gitlab.com
  HostName gitlab.com
  User git
  IdentityFile ~/.ssh/id_rsa
  StrictHostKeyChecking no
  UserKnownHostsFile ~/.ssh/known_hosts
  ConnectTimeout 10

Host bitbucket.org
  HostName bitbucket.org
  User git
  IdentityFile ~/.ssh/id_rsa
  StrictHostKeyChecking no
  UserKnownHostsFile ~/.ssh/known_hosts
  ConnectTimeout 10
SSH_CONFIG

chmod 600 "$HOME_DIR/.ssh/config"
chown "$OWNER_USERNAME:$OWNER_USERNAME" "$HOME_DIR/.ssh/config"

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Git configuration complete"

# ============================================================================
# AWS CREDENTIALS AND CONFIGURATION
# ============================================================================

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Setting up AWS SDK configuration..."

# Create AWS CLI directory
mkdir -p "$HOME_DIR/.aws"
chown -R "$OWNER_USERNAME:$OWNER_USERNAME" "$HOME_DIR/.aws"
chmod 700 "$HOME_DIR/.aws"

# AWS CLI configuration template (credentials to be injected via Secrets Manager or manually)
cat > "$HOME_DIR/.aws/config" <<'AWS_CONFIG'
[default]
region = ap-south-1
output = json

[profile hubble-dev]
region = ap-south-1
role_arn = arn:aws:iam::000000000000:role/LabsIndia-NeGD-RFP-Builder-IAM
source_profile = default
AWS_CONFIG

chown "$OWNER_USERNAME:$OWNER_USERNAME" "$HOME_DIR/.aws/config"
chmod 600 "$HOME_DIR/.aws/config"

echo "[$(date +'%Y-%m-%d %H:%M:%S')] AWS configuration template created (credentials to be injected separately)"

# ============================================================================
# ADDITIONAL PROVISIONING UTILITIES
# ============================================================================

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Installing additional utilities..."

# Install aws2-wrap for SSO profile management
pip3 install --quiet aws2-wrap

# Install useful Python tools
pip3 install --quiet \
  boto3 \
  botocore \
  click \
  pyyaml

# Create provisioning helper scripts directory
mkdir -p /opt/provisioning/scripts
mkdir -p /opt/provisioning/templates
chmod 755 /opt/provisioning /opt/provisioning/scripts /opt/provisioning/templates

# Helper script: Show installed versions
cat > /opt/provisioning/scripts/show-versions.sh <<'VERSIONS_SCRIPT'
#!/bin/bash
echo "=== Provisioning Box Installed Versions ==="
echo "Vault: $(vault version 2>/dev/null | head -1 || echo 'NOT RUNNING')"
echo "Terraform: $(terraform version | head -1)"
echo "Tfenv: $(tfenv --version 2>/dev/null || echo 'unknown')"
echo "Git: $(git --version)"
echo "AWS CLI: $(aws --version)"
echo "Python3: $(python3 --version)"
echo "aws2-wrap: $(aws2-wrap --version 2>/dev/null || echo 'installed')"
echo "========================================="
VERSIONS_SCRIPT
chmod +x /opt/provisioning/scripts/show-versions.sh

# Create provisioning status file
cat > /var/lib/provisioning-box-status.json <<'STATUS_JSON'
{
  "provisioning_completed": true,
  "timestamp": "$(date -u +'%Y-%m-%dT%H:%M:%SZ')",
  "components": {
    "vault": "installed",
    "terraform": "installed",
    "tfenv": "installed",
    "git": "installed",
    "aws_cli": "installed"
  },
  "next_steps": [
    "1. Inject AWS credentials into ~/.aws/credentials or use SSO",
    "2. Configure SSH keys for git access (~/.ssh/id_rsa)",
    "3. Start Vault service: systemctl start vault",
    "4. Initialize Vault: vault operator init",
    "5. Unseal Vault: vault operator unseal <key>"
  ]
}
STATUS_JSON

echo "[$(date +'%Y-%m-%d %H:%M:%S')] Additional utilities installed"

# ============================================================================
# FINAL CLEANUP AND SUMMARY
# ============================================================================

echo "[$(date +'%Y-%m-%d %H:%M:%S')] ========== PROVISIONING COMPLETE =========="
echo "[$(date +'%Y-%m-%d %H:%M:%S')] User: $OWNER_USERNAME"
echo "[$(date +'%Y-%m-%d %H:%M:%S')] Vault: Installed (not started - manual init required)"
echo "[$(date +'%Y-%m-%d %H:%M:%S')] Terraform: $(terraform version | head -1)"
echo "[$(date +'%Y-%m-%d %H:%M:%S')] Tfenv: Ready"
echo "[$(date +'%Y-%m-%d %H:%M:%S')] Git: Ready"
echo "[$(date +'%Y-%m-%d %H:%M:%S')] AWS CLI: Configured"
echo "[$(date +'%Y-%m-%d %H:%M:%S')] Next: SSH into instance and run 'vault operator init'"
echo "[$(date +'%Y-%m-%d %H:%M:%S')] ==========================================="

exit 0
