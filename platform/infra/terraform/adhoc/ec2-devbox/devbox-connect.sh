#!/usr/bin/env bash
#
# devbox-connect.sh - Connect to ML dev-box via AWS SSM Session Manager
#
# All traffic goes over the SSM channel (encrypted, IAM-authorized, audit-logged
# via CloudTrail). No bastion, no open ports, no SSH keys required (default mode).
#
# Usage: See --help or https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager.html

set -euo pipefail

# Defaults (overridable via env vars or CLI flags)
DEFAULT_INSTANCE_ID="i-0b3762c480c9198c8"
DEFAULT_PROFILE="hubble-dev"
DEFAULT_REGION="ap-south-1"
AWS_REGION="${DEFAULT_REGION}"

INSTANCE_ID="${DEVBOX_INSTANCE_ID:-${DEFAULT_INSTANCE_ID}}"
AWS_PROFILE="${AWS_PROFILE:-${DEFAULT_PROFILE}}"
AWS_REGION="${AWS_REGION:-${DEFAULT_REGION}}"

# Script directory (for terraform output lookup)
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Functions
usage() {
    cat <<EOF
devbox-connect.sh - Connect to ML dev-box via AWS SSM Session Manager

USAGE:
    devbox-connect.sh [OPTIONS] [COMMAND]

COMMANDS:
    shell                           Interactive SSM shell (default)
    forward PORT                    Forward same port local:remote (e.g., 8888)
    forward LOCAL:REMOTE            Forward local port to remote port
    forward-host HOST:PORT [LOCAL]  Forward through instance to remote host
    ssh-config [--write]            Print (or append) SSH config entry

OPTIONS:
    -h, --help                      Show this help
    -i, --instance-id ID            Instance ID (default: auto-detect or ${DEFAULT_INSTANCE_ID})
    -p, --profile PROFILE           AWS profile (default: ${DEFAULT_PROFILE})
    -r, --region REGION             AWS region (default: ${DEFAULT_REGION})

EXAMPLES:
    # Interactive shell
    ./devbox-connect.sh
    ./devbox-connect.sh shell

    # Forward Jupyter notebook
    ./devbox-connect.sh forward 8888
    # Then open: http://localhost:8888

    # Forward TensorBoard
    ./devbox-connect.sh forward 6006

    # Forward local 8080 to remote 8888
    ./devbox-connect.sh forward 8080:8888

    # Forward to private RDS through the instance
    ./devbox-connect.sh forward-host mydb.internal.amazonaws.com:5432 5432
    # Then connect: psql -h localhost -p 5432

    # Forward to Qdrant vector DB
    ./devbox-connect.sh forward-host qdrant.internal:6333 6333

    # One-time SSH config setup (enables real SSH commands)
    ./devbox-connect.sh ssh-config --write
    # Then use: ssh devbox-rfpb
    # Or: ssh -L 8888:localhost:8888 devbox-rfpb
    # Note: Requires your SSH public key in instance authorized_keys

ENVIRONMENT:
    DEVBOX_INSTANCE_ID              Override default instance ID
    AWS_PROFILE                     Override default profile
    AWS_REGION                      Override default region

All traffic uses SSM secure channel (IAM-authorized, CloudTrail-logged).
No public IP, no inbound SSH ports, no SSH keys required (except ssh-config mode).
EOF
    exit 0
}

log() {
    echo "[devbox-connect] $*" >&2
}

die() {
    log "ERROR: $*"
    exit 1
}

check_command() {
    local cmd="$1"
    local install_hint="${2:-}"
    if ! command -v "$cmd" &>/dev/null; then
        die "$cmd not found. ${install_hint}"
    fi
}

preflight_checks() {
    log "Running preflight checks..."

    # Check aws CLI
    check_command aws "Install from: https://aws.amazon.com/cli/"

    # Check session-manager-plugin
    if ! command -v session-manager-plugin &>/dev/null; then
        cat >&2 <<EOF
ERROR: session-manager-plugin not found.

Install on macOS:
    brew install --cask session-manager-plugin

Other platforms:
    https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html
EOF
        exit 1
    fi

    # Try to auto-detect instance ID from terraform output
    if [[ "${INSTANCE_ID}" == "${DEFAULT_INSTANCE_ID}" ]]; then
        if command -v terraform &>/dev/null; then
            local tf_output
            if tf_output=$(terraform -chdir="${SCRIPT_DIR}" output -raw instance_id 2>/dev/null); then
                if [[ -n "$tf_output" && "$tf_output" =~ ^i-[0-9a-f]+$ ]]; then
                    INSTANCE_ID="$tf_output"
                    log "Auto-detected instance ID from terraform: ${INSTANCE_ID}"
                fi
            fi
        fi
    fi

    # Verify AWS authentication
    log "Verifying AWS credentials (profile: ${AWS_PROFILE}, region: ${AWS_REGION})..."
    if ! aws sts get-caller-identity --profile "${AWS_PROFILE}" --region "${AWS_REGION}" &>/dev/null; then
        die "Authentication failed. Run: aws sso login --profile ${AWS_PROFILE}"
    fi

    # Verify instance is registered and online in SSM
    log "Checking instance ${INSTANCE_ID} in SSM..."
    local ping_status
    ping_status=$(aws ssm describe-instance-information \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" \
        --filters "Key=InstanceIds,Values=${INSTANCE_ID}" \
        --query 'InstanceInformationList[0].PingStatus' \
        --output text 2>/dev/null || echo "NOT_FOUND")

    if [[ "$ping_status" != "Online" ]]; then
        cat >&2 <<EOF
ERROR: Instance ${INSTANCE_ID} is not Online in SSM (status: ${ping_status}).

Possible causes:
  - Instance is stopped (start it first)
  - SSM agent not running on the instance
  - Instance IAM role (rfpb-dev-ml-devbox) not attached or lacks SSM permissions
  - Network connectivity issue

Check instance status:
    aws ec2 describe-instance-status --instance-ids ${INSTANCE_ID} --profile ${AWS_PROFILE} --region ${AWS_REGION}
EOF
        exit 1
    fi

    log "Preflight checks passed."
}

cmd_shell() {
    log "Starting interactive SSM shell session..."
    exec aws ssm start-session \
        --target "${INSTANCE_ID}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}"
}

cmd_forward() {
    local spec="$1"
    local local_port
    local remote_port

    if [[ "$spec" =~ ^([0-9]+):([0-9]+)$ ]]; then
        local_port="${BASH_REMATCH[1]}"
        remote_port="${BASH_REMATCH[2]}"
    elif [[ "$spec" =~ ^([0-9]+)$ ]]; then
        local_port="${BASH_REMATCH[1]}"
        remote_port="${BASH_REMATCH[1]}"
    else
        die "Invalid port specification: $spec. Use PORT or LOCAL:REMOTE"
    fi

    log "Forwarding localhost:${local_port} -> instance:${remote_port}"
    log "Press Ctrl+C to stop."

    exec aws ssm start-session \
        --target "${INSTANCE_ID}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" \
        --document-name AWS-StartPortForwardingSession \
        --parameters "{\"portNumber\":[\"${remote_port}\"],\"localPortNumber\":[\"${local_port}\"]}"
}

cmd_forward_host() {
    local host_spec="$1"
    local local_port="${2:-}"

    if ! [[ "$host_spec" =~ ^([^:]+):([0-9]+)$ ]]; then
        die "Invalid host specification: $host_spec. Use HOST:PORT"
    fi

    local remote_host="${BASH_REMATCH[1]}"
    local remote_port="${BASH_REMATCH[2]}"

    if [[ -z "$local_port" ]]; then
        local_port="$remote_port"
    fi

    log "Forwarding localhost:${local_port} -> ${remote_host}:${remote_port} (via instance)"
    log "Press Ctrl+C to stop."

    exec aws ssm start-session \
        --target "${INSTANCE_ID}" \
        --profile "${AWS_PROFILE}" \
        --region "${AWS_REGION}" \
        --document-name AWS-StartPortForwardingSessionToRemoteHost \
        --parameters "{\"host\":[\"${remote_host}\"],\"portNumber\":[\"${remote_port}\"],\"localPortNumber\":[\"${local_port}\"]}"
}

cmd_ssh_config() {
    local write_mode=false
    if [[ "${1:-}" == "--write" ]]; then
        write_mode=true
    fi

    local config_entry
    config_entry=$(cat <<EOF

# ML dev-box via SSM (generated by devbox-connect.sh)
Host devbox-rfpb
  HostName ${INSTANCE_ID}
  User ubuntu
  ProxyCommand sh -c "aws ssm start-session --target %h --document-name AWS-StartSSHSession --parameters portNumber=%p --profile ${AWS_PROFILE} --region ${AWS_REGION}"
EOF
)

    if [[ "$write_mode" == true ]]; then
        local ssh_config="$HOME/.ssh/config"

        # Create .ssh directory if it doesn't exist
        mkdir -p "$HOME/.ssh"
        chmod 700 "$HOME/.ssh"

        # Check if entry already exists
        if [[ -f "$ssh_config" ]] && grep -q "Host devbox-rfpb" "$ssh_config"; then
            log "SSH config entry for 'devbox-rfpb' already exists in $ssh_config"
            log "Skipping write. Remove existing entry first if you want to update."
            exit 0
        fi

        # Append to config
        echo "$config_entry" >> "$ssh_config"
        chmod 600 "$ssh_config"

        log "SSH config entry appended to $ssh_config"
        log ""
        log "You can now use:"
        log "  ssh devbox-rfpb"
        log "  ssh -L 8888:localhost:8888 devbox-rfpb"
        log ""
        log "Note: This mode requires your SSH public key in the instance's authorized_keys"
    else
        echo "$config_entry"
        log ""
        log "To write this to ~/.ssh/config, run:"
        log "  $0 ssh-config --write"
    fi
}

# Parse arguments
COMMAND=""
FORWARD_SPEC=""
FORWARD_HOST_SPEC=""
FORWARD_LOCAL_PORT=""
SSH_CONFIG_WRITE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            usage
            ;;
        -i|--instance-id)
            INSTANCE_ID="$2"
            shift 2
            ;;
        -p|--profile)
            AWS_PROFILE="$2"
            shift 2
            ;;
        -r|--region)
            AWS_REGION="$2"
            shift 2
            ;;
        shell)
            COMMAND="shell"
            shift
            ;;
        forward)
            COMMAND="forward"
            shift
            if [[ $# -eq 0 ]]; then
                die "forward command requires PORT or LOCAL:REMOTE"
            fi
            FORWARD_SPEC="$1"
            shift
            ;;
        forward-host)
            COMMAND="forward-host"
            shift
            if [[ $# -eq 0 ]]; then
                die "forward-host command requires HOST:PORT [LOCAL_PORT]"
            fi
            FORWARD_HOST_SPEC="$1"
            shift
            if [[ $# -gt 0 && ! "$1" =~ ^- ]]; then
                FORWARD_LOCAL_PORT="$1"
                shift
            fi
            ;;
        ssh-config)
            COMMAND="ssh-config"
            shift
            if [[ $# -gt 0 && "$1" == "--write" ]]; then
                SSH_CONFIG_WRITE="--write"
                shift
            fi
            ;;
        *)
            die "Unknown argument: $1. Use --help for usage."
            ;;
    esac
done

# Default to shell if no command specified
if [[ -z "$COMMAND" ]]; then
    COMMAND="shell"
fi

# Run preflight checks
preflight_checks

# Execute command
case "$COMMAND" in
    shell)
        cmd_shell
        ;;
    forward)
        cmd_forward "$FORWARD_SPEC"
        ;;
    forward-host)
        cmd_forward_host "$FORWARD_HOST_SPEC" "$FORWARD_LOCAL_PORT"
        ;;
    ssh-config)
        cmd_ssh_config "$SSH_CONFIG_WRITE"
        ;;
    *)
        die "Unknown command: $COMMAND"
        ;;
esac
