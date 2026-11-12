#!/usr/bin/env bash
set -euo pipefail

###############################################################################
# rotate-secrets.sh - AWS Secrets Manager Rotation Trigger Script
#
# Manages rotation, verification, and synchronization of secrets for the
# MLOps infrastructure stack.
#
# Usage:
#   ./rotate-secrets.sh --action rotate [--secret-name <name>] [--region <region>] [--dry-run]
#   ./rotate-secrets.sh --action status [--region <region>]
#   ./rotate-secrets.sh --action list [--region <region>]
#   ./rotate-secrets.sh --action verify [--secret-name <name>] [--region <region>]
#   ./rotate-secrets.sh --action force-sync [--secret-name <name>] [--region <region>] [--dry-run]
###############################################################################

# ─────────────────────────────────────────────────────────────────────────────
# Configuration
# ─────────────────────────────────────────────────────────────────────────────

readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"

# Default region - override with --region
DEFAULT_REGION="${AWS_DEFAULT_REGION:-ap-south-1}"

# SNS topic for alerts
SNS_ALERT_TOPIC="${ROTATION_SNS_TOPIC:-arn:aws:sns:${DEFAULT_REGION}:${AWS_ACCOUNT_ID:-000000000000}:mlops-secret-rotation-alerts}"

# CloudWatch log group for audit
CW_LOG_GROUP="${ROTATION_LOG_GROUP:-/mlops/security/secret-rotation}"

# Kubernetes namespace for ExternalSecrets
K8S_NAMESPACE="${K8S_NAMESPACE:-mlops}"

# Rotation wait timeout (seconds)
ROTATION_TIMEOUT="${ROTATION_TIMEOUT:-300}"

# Managed secrets registry
declare -A MANAGED_SECRETS=(
  ["mlops-rds-credentials"]="RDS PostgreSQL database credentials"
  ["mlflow-api-key"]="MLflow tracking server API key"
  ["opensearch-credentials"]="OpenSearch admin credentials"
  ["valkey-auth-token"]="Valkey/Redis authentication token"
  ["langfuse-credentials"]="LangFuse API keys"
  ["model-store-credentials"]="S3 access keys for model storage"
  ["qdrant-api-key"]="Qdrant vector database API key"
)

# Mapping of secrets to Kubernetes ExternalSecret names
declare -A SECRET_TO_EXTERNALSECRET=(
  ["mlops-rds-credentials"]="rds-credentials"
  ["mlflow-api-key"]="mlflow-credentials"
  ["opensearch-credentials"]="opensearch-credentials"
  ["valkey-auth-token"]="valkey-credentials"
  ["langfuse-credentials"]="langfuse-credentials"
  ["model-store-credentials"]="model-store-credentials"
  ["qdrant-api-key"]="qdrant-credentials"
)

# Mapping of secrets to affected Kubernetes deployments
declare -A SECRET_TO_DEPLOYMENTS=(
  ["mlops-rds-credentials"]="mlflow-server,langfuse,airflow-webserver,airflow-scheduler"
  ["mlflow-api-key"]="mlflow-server,training-jobs"
  ["opensearch-credentials"]="opensearch-dashboards,fluentbit"
  ["valkey-auth-token"]="mlflow-server,airflow-celery-worker"
  ["langfuse-credentials"]="langfuse,evaluation-service"
  ["model-store-credentials"]="model-serving,training-jobs"
  ["qdrant-api-key"]="qdrant,retrieval-service"
)

# ─────────────────────────────────────────────────────────────────────────────
# Logging
# ─────────────────────────────────────────────────────────────────────────────

readonly RED='\033[0;31m'
readonly YELLOW='\033[0;33m'
readonly GREEN='\033[0;32m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'

log_info() {
  local ts
  ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  echo -e "${BLUE}[INFO]${NC}  ${ts} ${SCRIPT_NAME}: $*" >&2
}

log_warn() {
  local ts
  ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  echo -e "${YELLOW}[WARN]${NC}  ${ts} ${SCRIPT_NAME}: $*" >&2
}

log_error() {
  local ts
  ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  echo -e "${RED}[ERROR]${NC} ${ts} ${SCRIPT_NAME}: $*" >&2
}

log_success() {
  local ts
  ts="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
  echo -e "${GREEN}[OK]${NC}    ${ts} ${SCRIPT_NAME}: $*" >&2
}

# ─────────────────────────────────────────────────────────────────────────────
# Audit Logging (CloudWatch)
# ─────────────────────────────────────────────────────────────────────────────

audit_log() {
  local event_type="$1"
  local secret_name="${2:-all}"
  local status="$3"
  local details="${4:-}"

  local log_event
  log_event=$(cat <<EOF
{
  "timestamp": "$(date -u +"%Y-%m-%dT%H:%M:%SZ")",
  "event_type": "${event_type}",
  "secret_name": "${secret_name}",
  "status": "${status}",
  "details": "${details}",
  "operator": "$(whoami)",
  "hostname": "$(hostname)",
  "script_version": "1.0.0"
}
EOF
)

  if [[ "${DRY_RUN}" == "true" ]]; then
    log_info "[DRY-RUN] Would log to CloudWatch: ${log_event}"
    return 0
  fi

  # Ensure log group and stream exist
  local log_stream="rotation-events/${TIMESTAMP}"

  aws logs create-log-group \
    --log-group-name "${CW_LOG_GROUP}" \
    --region "${REGION}" 2>/dev/null || true

  aws logs create-log-stream \
    --log-group-name "${CW_LOG_GROUP}" \
    --log-stream-name "${log_stream}" \
    --region "${REGION}" 2>/dev/null || true

  aws logs put-log-events \
    --log-group-name "${CW_LOG_GROUP}" \
    --log-stream-name "${log_stream}" \
    --log-events "timestamp=$(date +%s%3N),message=${log_event}" \
    --region "${REGION}" >/dev/null 2>&1 || \
    log_warn "Failed to write audit log to CloudWatch"
}

# ─────────────────────────────────────────────────────────────────────────────
# Alerting (SNS)
# ─────────────────────────────────────────────────────────────────────────────

send_alert() {
  local subject="$1"
  local message="$2"
  local severity="${3:-WARNING}"

  local full_message
  full_message=$(cat <<EOF
[${severity}] Secret Rotation Alert

Subject: ${subject}
Time: $(date -u +"%Y-%m-%dT%H:%M:%SZ")
Region: ${REGION}
Operator: $(whoami)

Details:
${message}

---
This is an automated alert from the MLOps secret rotation system.
EOF
)

  if [[ "${DRY_RUN}" == "true" ]]; then
    log_info "[DRY-RUN] Would send SNS alert: ${subject}"
    return 0
  fi

  aws sns publish \
    --topic-arn "${SNS_ALERT_TOPIC}" \
    --subject "[MLOps-${severity}] ${subject}" \
    --message "${full_message}" \
    --region "${REGION}" >/dev/null 2>&1 || \
    log_warn "Failed to send SNS alert - topic may not exist"
}

# ─────────────────────────────────────────────────────────────────────────────
# Permission Validation
# ─────────────────────────────────────────────────────────────────────────────

validate_aws_permissions() {
  log_info "Validating AWS permissions..."

  local required_actions=(
    "secretsmanager:DescribeSecret"
    "secretsmanager:GetSecretValue"
    "secretsmanager:RotateSecret"
    "secretsmanager:ListSecrets"
    "logs:CreateLogGroup"
    "logs:CreateLogStream"
    "logs:PutLogEvents"
    "sns:Publish"
  )

  # Verify caller identity
  local caller_identity
  if ! caller_identity=$(aws sts get-caller-identity --region "${REGION}" 2>&1); then
    log_error "Cannot authenticate to AWS. Ensure credentials are configured."
    log_error "Details: ${caller_identity}"
    exit 1
  fi

  local account_id arn
  account_id=$(echo "${caller_identity}" | jq -r '.Account')
  arn=$(echo "${caller_identity}" | jq -r '.Arn')
  log_info "Authenticated as: ${arn} (Account: ${account_id})"

  # Test basic Secrets Manager access
  if ! aws secretsmanager list-secrets \
    --max-results 1 \
    --region "${REGION}" >/dev/null 2>&1; then
    log_error "Insufficient permissions: cannot list secrets"
    log_error "Required actions: ${required_actions[*]}"
    exit 1
  fi

  log_success "AWS permissions validated"
}

# ─────────────────────────────────────────────────────────────────────────────
# Secret Operations
# ─────────────────────────────────────────────────────────────────────────────

get_secret_metadata() {
  local secret_name="$1"

  aws secretsmanager describe-secret \
    --secret-id "${secret_name}" \
    --region "${REGION}" 2>/dev/null
}

wait_for_rotation() {
  local secret_name="$1"
  local timeout="${2:-${ROTATION_TIMEOUT}}"
  local elapsed=0
  local interval=10

  log_info "Waiting for rotation to complete for '${secret_name}' (timeout: ${timeout}s)..."

  while [[ ${elapsed} -lt ${timeout} ]]; do
    local metadata
    metadata=$(get_secret_metadata "${secret_name}")

    # Check if there are versions in AWSPENDING stage
    local has_pending
    has_pending=$(echo "${metadata}" | jq -r '
      .VersionIdsToStages // {} |
      to_entries |
      map(select(.value | contains(["AWSPENDING"]))) |
      length
    ')

    if [[ "${has_pending}" == "0" ]]; then
      log_success "Rotation completed for '${secret_name}'"
      return 0
    fi

    sleep "${interval}"
    elapsed=$((elapsed + interval))
    log_info "  ...still rotating (${elapsed}s elapsed)"
  done

  log_error "Rotation timed out for '${secret_name}' after ${timeout}s"
  return 1
}

# ─────────────────────────────────────────────────────────────────────────────
# Verification Functions
# ─────────────────────────────────────────────────────────────────────────────

verify_rds_credentials() {
  local secret_value="$1"

  local host port username password dbname
  host=$(echo "${secret_value}" | jq -r '.host')
  port=$(echo "${secret_value}" | jq -r '.port // 5432')
  username=$(echo "${secret_value}" | jq -r '.username')
  password=$(echo "${secret_value}" | jq -r '.password')
  dbname=$(echo "${secret_value}" | jq -r '.dbname // "mlops"')

  if command -v pg_isready >/dev/null 2>&1; then
    if PGPASSWORD="${password}" pg_isready \
      -h "${host}" -p "${port}" -U "${username}" -d "${dbname}" \
      -t 5 >/dev/null 2>&1; then
      return 0
    fi
  else
    # Fallback: attempt a TCP connection
    if timeout 5 bash -c "echo >/dev/tcp/${host}/${port}" 2>/dev/null; then
      log_info "  TCP connectivity to RDS confirmed (pg_isready not available for full auth check)"
      return 0
    fi
  fi
  return 1
}

verify_opensearch_credentials() {
  local secret_value="$1"

  local endpoint username password
  endpoint=$(echo "${secret_value}" | jq -r '.endpoint')
  username=$(echo "${secret_value}" | jq -r '.username')
  password=$(echo "${secret_value}" | jq -r '.password')

  local http_code
  http_code=$(curl -sf -o /dev/null -w "%{http_code}" \
    -u "${username}:${password}" \
    "${endpoint}/_cluster/health" \
    --connect-timeout 5 --max-time 10 2>/dev/null || echo "000")

  [[ "${http_code}" == "200" ]]
}

verify_valkey_auth() {
  local secret_value="$1"

  local host port token
  host=$(echo "${secret_value}" | jq -r '.host')
  port=$(echo "${secret_value}" | jq -r '.port // 6379')
  token=$(echo "${secret_value}" | jq -r '.auth_token // .password')

  if command -v redis-cli >/dev/null 2>&1; then
    if redis-cli -h "${host}" -p "${port}" -a "${token}" \
      --no-auth-warning ping 2>/dev/null | grep -q "PONG"; then
      return 0
    fi
  else
    if timeout 5 bash -c "echo >/dev/tcp/${host}/${port}" 2>/dev/null; then
      log_info "  TCP connectivity to Valkey confirmed (redis-cli not available for full auth check)"
      return 0
    fi
  fi
  return 1
}

verify_mlflow_api_key() {
  local secret_value="$1"

  local endpoint api_key
  endpoint=$(echo "${secret_value}" | jq -r '.endpoint // .tracking_uri')
  api_key=$(echo "${secret_value}" | jq -r '.api_key // .token')

  local http_code
  http_code=$(curl -sf -o /dev/null -w "%{http_code}" \
    -H "Authorization: Bearer ${api_key}" \
    "${endpoint}/api/2.0/mlflow/experiments/list?max_results=1" \
    --connect-timeout 5 --max-time 10 2>/dev/null || echo "000")

  [[ "${http_code}" == "200" ]]
}

verify_langfuse_credentials() {
  local secret_value="$1"

  local endpoint public_key secret_key
  endpoint=$(echo "${secret_value}" | jq -r '.endpoint // .host')
  public_key=$(echo "${secret_value}" | jq -r '.public_key')
  secret_key=$(echo "${secret_value}" | jq -r '.secret_key')

  local http_code
  http_code=$(curl -sf -o /dev/null -w "%{http_code}" \
    -u "${public_key}:${secret_key}" \
    "${endpoint}/api/public/health" \
    --connect-timeout 5 --max-time 10 2>/dev/null || echo "000")

  [[ "${http_code}" == "200" ]]
}

verify_model_store_credentials() {
  local secret_value="$1"

  local access_key secret_key bucket
  access_key=$(echo "${secret_value}" | jq -r '.aws_access_key_id // .access_key')
  secret_key=$(echo "${secret_value}" | jq -r '.aws_secret_access_key // .secret_key')
  bucket=$(echo "${secret_value}" | jq -r '.bucket // "mlops-model-store"')

  if AWS_ACCESS_KEY_ID="${access_key}" AWS_SECRET_ACCESS_KEY="${secret_key}" \
    aws s3 ls "s3://${bucket}/" \
    --max-items 1 --region "${REGION}" >/dev/null 2>&1; then
    return 0
  fi
  return 1
}

verify_qdrant_api_key() {
  local secret_value="$1"

  local endpoint api_key
  endpoint=$(echo "${secret_value}" | jq -r '.endpoint // .host')
  api_key=$(echo "${secret_value}" | jq -r '.api_key')

  local http_code
  http_code=$(curl -sf -o /dev/null -w "%{http_code}" \
    -H "api-key: ${api_key}" \
    "${endpoint}/collections" \
    --connect-timeout 5 --max-time 10 2>/dev/null || echo "000")

  [[ "${http_code}" == "200" ]]
}

verify_secret() {
  local secret_name="$1"

  log_info "Verifying secret '${secret_name}'..."

  local secret_value
  if ! secret_value=$(aws secretsmanager get-secret-value \
    --secret-id "${secret_name}" \
    --region "${REGION}" \
    --query 'SecretString' \
    --output text 2>&1); then
    log_error "  Failed to retrieve secret value: ${secret_value}"
    return 1
  fi

  local result=0
  case "${secret_name}" in
    mlops-rds-credentials)
      verify_rds_credentials "${secret_value}" || result=1
      ;;
    mlflow-api-key)
      verify_mlflow_api_key "${secret_value}" || result=1
      ;;
    opensearch-credentials)
      verify_opensearch_credentials "${secret_value}" || result=1
      ;;
    valkey-auth-token)
      verify_valkey_auth "${secret_value}" || result=1
      ;;
    langfuse-credentials)
      verify_langfuse_credentials "${secret_value}" || result=1
      ;;
    model-store-credentials)
      verify_model_store_credentials "${secret_value}" || result=1
      ;;
    qdrant-api-key)
      verify_qdrant_api_key "${secret_value}" || result=1
      ;;
    *)
      log_warn "  No verification function for '${secret_name}'"
      return 0
      ;;
  esac

  if [[ ${result} -eq 0 ]]; then
    log_success "  Secret '${secret_name}' verified successfully"
  else
    log_error "  Secret '${secret_name}' verification FAILED"
  fi

  return ${result}
}

# ─────────────────────────────────────────────────────────────────────────────
# Action: rotate
# ─────────────────────────────────────────────────────────────────────────────

do_rotate() {
  local target_secret="${1:-}"
  local secrets_to_rotate=()
  local failed_secrets=()
  local succeeded_secrets=()

  if [[ -n "${target_secret}" ]]; then
    if [[ -z "${MANAGED_SECRETS[${target_secret}]+_}" ]]; then
      log_error "Unknown secret '${target_secret}'. Use --action list to see managed secrets."
      exit 1
    fi
    secrets_to_rotate=("${target_secret}")
  else
    secrets_to_rotate=("${!MANAGED_SECRETS[@]}")
  fi

  log_info "Starting rotation for ${#secrets_to_rotate[@]} secret(s)..."
  audit_log "ROTATION_STARTED" "${target_secret:-all}" "INITIATED" "Secrets: ${secrets_to_rotate[*]}"

  for secret in "${secrets_to_rotate[@]}"; do
    log_info "─────────────────────────────────────────"
    log_info "Rotating: ${secret} (${MANAGED_SECRETS[${secret}]})"

    # Check if secret exists and has rotation configured
    local metadata
    if ! metadata=$(get_secret_metadata "${secret}" 2>&1); then
      log_error "  Secret '${secret}' not found in Secrets Manager"
      failed_secrets+=("${secret}")
      audit_log "ROTATION_FAILED" "${secret}" "ERROR" "Secret not found"
      continue
    fi

    local rotation_enabled
    rotation_enabled=$(echo "${metadata}" | jq -r '.RotationEnabled // false')

    if [[ "${rotation_enabled}" != "true" ]]; then
      log_warn "  Rotation is not enabled for '${secret}'. Skipping."
      log_warn "  Enable rotation with: aws secretsmanager rotate-secret --secret-id ${secret} --rotation-lambda-arn <arn>"
      failed_secrets+=("${secret}")
      audit_log "ROTATION_SKIPPED" "${secret}" "WARNING" "Rotation not enabled"
      continue
    fi

    if [[ "${DRY_RUN}" == "true" ]]; then
      log_info "  [DRY-RUN] Would trigger rotation for '${secret}'"
      succeeded_secrets+=("${secret}")
      continue
    fi

    # Trigger rotation
    if ! aws secretsmanager rotate-secret \
      --secret-id "${secret}" \
      --region "${REGION}" >/dev/null 2>&1; then
      log_error "  Failed to trigger rotation for '${secret}'"
      failed_secrets+=("${secret}")
      audit_log "ROTATION_FAILED" "${secret}" "ERROR" "Failed to trigger rotation"
      send_alert "Rotation Failed: ${secret}" "Failed to trigger rotation for secret '${secret}'" "CRITICAL"
      continue
    fi

    log_info "  Rotation triggered successfully"

    # Wait for rotation to complete
    if ! wait_for_rotation "${secret}"; then
      failed_secrets+=("${secret}")
      audit_log "ROTATION_FAILED" "${secret}" "ERROR" "Rotation timed out"
      send_alert "Rotation Timeout: ${secret}" "Rotation timed out for secret '${secret}' after ${ROTATION_TIMEOUT}s" "CRITICAL"
      continue
    fi

    # Verify the new credentials work
    if verify_secret "${secret}"; then
      succeeded_secrets+=("${secret}")
      audit_log "ROTATION_COMPLETED" "${secret}" "SUCCESS" "New credentials verified"
    else
      failed_secrets+=("${secret}")
      audit_log "ROTATION_FAILED" "${secret}" "ERROR" "Post-rotation verification failed"
      send_alert "Rotation Verification Failed: ${secret}" \
        "Secret '${secret}' was rotated but the new credentials failed verification. Manual intervention required." \
        "CRITICAL"
    fi
  done

  # Summary
  log_info "═══════════════════════════════════════════"
  log_info "Rotation Summary:"
  log_info "  Total:     ${#secrets_to_rotate[@]}"
  log_success "  Succeeded: ${#succeeded_secrets[@]}"
  if [[ ${#failed_secrets[@]} -gt 0 ]]; then
    log_error "  Failed:    ${#failed_secrets[@]} (${failed_secrets[*]})"
    audit_log "ROTATION_BATCH_COMPLETED" "all" "PARTIAL_FAILURE" \
      "Succeeded: ${#succeeded_secrets[@]}, Failed: ${#failed_secrets[@]}"
    return 1
  else
    audit_log "ROTATION_BATCH_COMPLETED" "all" "SUCCESS" \
      "All ${#succeeded_secrets[@]} secrets rotated successfully"
  fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Action: status
# ─────────────────────────────────────────────────────────────────────────────

do_status() {
  log_info "Fetching rotation status for all managed secrets..."
  echo ""
  printf "%-30s %-12s %-24s %-24s %s\n" "SECRET" "ROTATION" "LAST ROTATED" "NEXT ROTATION" "DESCRIPTION"
  printf "%-30s %-12s %-24s %-24s %s\n" "──────" "────────" "────────────" "─────────────" "───────────"

  for secret in "${!MANAGED_SECRETS[@]}"; do
    local metadata
    if ! metadata=$(get_secret_metadata "${secret}" 2>/dev/null); then
      printf "%-30s %-12s %-24s %-24s %s\n" \
        "${secret}" "NOT FOUND" "-" "-" "${MANAGED_SECRETS[${secret}]}"
      continue
    fi

    local rotation_enabled last_rotated next_rotation
    rotation_enabled=$(echo "${metadata}" | jq -r 'if .RotationEnabled then "ENABLED" else "DISABLED" end')
    last_rotated=$(echo "${metadata}" | jq -r '.LastRotatedDate // "Never"')
    next_rotation=$(echo "${metadata}" | jq -r '.NextRotationDate // "N/A"')

    # Format dates if possible
    if [[ "${last_rotated}" != "Never" ]]; then
      last_rotated=$(date -d "@$(echo "${last_rotated}" | cut -d. -f1)" "+%Y-%m-%d %H:%M UTC" 2>/dev/null || echo "${last_rotated}")
    fi
    if [[ "${next_rotation}" != "N/A" ]]; then
      next_rotation=$(date -d "@$(echo "${next_rotation}" | cut -d. -f1)" "+%Y-%m-%d %H:%M UTC" 2>/dev/null || echo "${next_rotation}")
    fi

    printf "%-30s %-12s %-24s %-24s %s\n" \
      "${secret}" "${rotation_enabled}" "${last_rotated}" "${next_rotation}" "${MANAGED_SECRETS[${secret}]}"
  done
  echo ""
}

# ─────────────────────────────────────────────────────────────────────────────
# Action: list
# ─────────────────────────────────────────────────────────────────────────────

do_list() {
  log_info "Listing all managed secrets..."
  echo ""

  for secret in "${!MANAGED_SECRETS[@]}"; do
    echo "Secret: ${secret}"
    echo "  Description: ${MANAGED_SECRETS[${secret}]}"
    echo "  ExternalSecret: ${SECRET_TO_EXTERNALSECRET[${secret}]:-N/A}"
    echo "  Affected Deployments: ${SECRET_TO_DEPLOYMENTS[${secret}]:-N/A}"

    local metadata
    if metadata=$(get_secret_metadata "${secret}" 2>/dev/null); then
      local arn tags created
      arn=$(echo "${metadata}" | jq -r '.ARN // "N/A"')
      created=$(echo "${metadata}" | jq -r '.CreatedDate // "N/A"')
      tags=$(echo "${metadata}" | jq -r '(.Tags // []) | map("\(.Key)=\(.Value)") | join(", ")')

      echo "  ARN: ${arn}"
      echo "  Created: ${created}"
      [[ -n "${tags}" ]] && echo "  Tags: ${tags}"
    else
      echo "  Status: NOT FOUND in Secrets Manager"
    fi
    echo ""
  done
}

# ─────────────────────────────────────────────────────────────────────────────
# Action: verify
# ─────────────────────────────────────────────────────────────────────────────

do_verify() {
  local target_secret="${1:-}"
  local secrets_to_verify=()
  local failed=0

  if [[ -n "${target_secret}" ]]; then
    if [[ -z "${MANAGED_SECRETS[${target_secret}]+_}" ]]; then
      log_error "Unknown secret '${target_secret}'. Use --action list to see managed secrets."
      exit 1
    fi
    secrets_to_verify=("${target_secret}")
  else
    secrets_to_verify=("${!MANAGED_SECRETS[@]}")
  fi

  log_info "Verifying ${#secrets_to_verify[@]} secret(s)..."
  echo ""

  for secret in "${secrets_to_verify[@]}"; do
    if verify_secret "${secret}"; then
      audit_log "VERIFICATION_PASSED" "${secret}" "SUCCESS" ""
    else
      failed=$((failed + 1))
      audit_log "VERIFICATION_FAILED" "${secret}" "ERROR" "Connectivity check failed"
    fi
  done

  echo ""
  log_info "Verification complete: $((${#secrets_to_verify[@]} - failed))/${#secrets_to_verify[@]} passed"

  if [[ ${failed} -gt 0 ]]; then
    send_alert "Secret Verification Failed" \
      "${failed} secret(s) failed verification. Run with --action verify for details." \
      "WARNING"
    return 1
  fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Action: force-sync
# ─────────────────────────────────────────────────────────────────────────────

do_force_sync() {
  local target_secret="${1:-}"
  local secrets_to_sync=()

  if [[ -n "${target_secret}" ]]; then
    if [[ -z "${MANAGED_SECRETS[${target_secret}]+_}" ]]; then
      log_error "Unknown secret '${target_secret}'. Use --action list to see managed secrets."
      exit 1
    fi
    secrets_to_sync=("${target_secret}")
  else
    secrets_to_sync=("${!MANAGED_SECRETS[@]}")
  fi

  log_info "Force-syncing ${#secrets_to_sync[@]} secret(s) to Kubernetes..."
  audit_log "FORCE_SYNC_STARTED" "${target_secret:-all}" "INITIATED" ""

  # Verify kubectl is available
  if ! command -v kubectl >/dev/null 2>&1; then
    log_error "kubectl not found in PATH. Cannot sync to Kubernetes."
    exit 1
  fi

  # Verify cluster connectivity
  if ! kubectl cluster-info >/dev/null 2>&1; then
    log_error "Cannot connect to Kubernetes cluster. Check kubeconfig."
    exit 1
  fi

  local failed_syncs=()

  for secret in "${secrets_to_sync[@]}"; do
    local external_secret="${SECRET_TO_EXTERNALSECRET[${secret}]:-}"
    if [[ -z "${external_secret}" ]]; then
      log_warn "  No ExternalSecret mapping for '${secret}'. Skipping."
      continue
    fi

    log_info "  Syncing '${secret}' -> ExternalSecret '${external_secret}'..."

    if [[ "${DRY_RUN}" == "true" ]]; then
      log_info "    [DRY-RUN] Would annotate ExternalSecret '${external_secret}' to force refresh"
      log_info "    [DRY-RUN] Would restart deployments: ${SECRET_TO_DEPLOYMENTS[${secret}]:-none}"
      continue
    fi

    # Trigger ExternalSecret refresh by annotating with current timestamp
    if ! kubectl annotate externalsecret "${external_secret}" \
      -n "${K8S_NAMESPACE}" \
      "force-sync=${TIMESTAMP}" \
      --overwrite 2>/dev/null; then
      log_error "    Failed to annotate ExternalSecret '${external_secret}'"
      failed_syncs+=("${secret}")
      continue
    fi

    # Wait for sync
    log_info "    Waiting for ExternalSecret to sync..."
    local sync_timeout=60
    local sync_elapsed=0
    local synced=false

    while [[ ${sync_elapsed} -lt ${sync_timeout} ]]; do
      local sync_status
      sync_status=$(kubectl get externalsecret "${external_secret}" \
        -n "${K8S_NAMESPACE}" \
        -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null)

      if [[ "${sync_status}" == "True" ]]; then
        synced=true
        break
      fi
      sleep 5
      sync_elapsed=$((sync_elapsed + 5))
    done

    if [[ "${synced}" != "true" ]]; then
      log_warn "    ExternalSecret sync did not complete within ${sync_timeout}s"
      failed_syncs+=("${secret}")
      continue
    fi

    log_success "    ExternalSecret '${external_secret}' synced"

    # Restart affected deployments
    local deployments="${SECRET_TO_DEPLOYMENTS[${secret}]:-}"
    if [[ -n "${deployments}" ]]; then
      log_info "    Restarting affected deployments..."
      IFS=',' read -ra deploy_array <<< "${deployments}"
      for deployment in "${deploy_array[@]}"; do
        if kubectl get deployment "${deployment}" -n "${K8S_NAMESPACE}" >/dev/null 2>&1; then
          kubectl rollout restart deployment/"${deployment}" -n "${K8S_NAMESPACE}" 2>/dev/null && \
            log_info "      Restarted deployment/${deployment}" || \
            log_warn "      Failed to restart deployment/${deployment}"
        elif kubectl get statefulset "${deployment}" -n "${K8S_NAMESPACE}" >/dev/null 2>&1; then
          kubectl rollout restart statefulset/"${deployment}" -n "${K8S_NAMESPACE}" 2>/dev/null && \
            log_info "      Restarted statefulset/${deployment}" || \
            log_warn "      Failed to restart statefulset/${deployment}"
        else
          log_warn "      Deployment/StatefulSet '${deployment}' not found"
        fi
      done
    fi
  done

  if [[ ${#failed_syncs[@]} -gt 0 ]]; then
    log_error "Force-sync completed with ${#failed_syncs[@]} failure(s): ${failed_syncs[*]}"
    audit_log "FORCE_SYNC_COMPLETED" "${target_secret:-all}" "PARTIAL_FAILURE" \
      "Failed: ${failed_syncs[*]}"
    send_alert "Force-Sync Partial Failure" \
      "Force-sync failed for: ${failed_syncs[*]}" "WARNING"
    return 1
  else
    log_success "Force-sync completed successfully"
    audit_log "FORCE_SYNC_COMPLETED" "${target_secret:-all}" "SUCCESS" ""
  fi
}

# ─────────────────────────────────────────────────────────────────────────────
# Usage
# ─────────────────────────────────────────────────────────────────────────────

usage() {
  cat <<EOF
Usage: ${SCRIPT_NAME} --action <action> [options]

Actions:
  rotate      Trigger rotation for specified secret or all managed secrets
  status      Show rotation status for all managed secrets
  list        List all managed secrets with metadata
  verify      Test that current secret values are valid
  force-sync  Sync secrets to Kubernetes via ExternalSecrets operator

Options:
  --action <action>       Required. One of: rotate, status, list, verify, force-sync
  --secret-name <name>    Target a specific secret (optional; defaults to all)
  --region <region>       AWS region (default: ${DEFAULT_REGION})
  --dry-run               Show what would be done without making changes
  -h, --help              Show this help message

Managed Secrets:
EOF

  for secret in "${!MANAGED_SECRETS[@]}"; do
    printf "  %-30s %s\n" "${secret}" "${MANAGED_SECRETS[${secret}]}"
  done

  cat <<EOF

Environment Variables:
  AWS_DEFAULT_REGION        Default AWS region
  AWS_ACCOUNT_ID            AWS account ID (used for SNS topic ARN)
  ROTATION_SNS_TOPIC        SNS topic ARN for alerts (overrides default)
  ROTATION_LOG_GROUP        CloudWatch log group for audit
  K8S_NAMESPACE             Kubernetes namespace (default: mlops)
  ROTATION_TIMEOUT          Rotation wait timeout in seconds (default: 300)

Examples:
  # Rotate all secrets
  ${SCRIPT_NAME} --action rotate

  # Rotate a specific secret
  ${SCRIPT_NAME} --action rotate --secret-name mlops-rds-credentials

  # Check rotation status
  ${SCRIPT_NAME} --action status

  # Verify all credentials are valid
  ${SCRIPT_NAME} --action verify

  # Force sync secrets to Kubernetes
  ${SCRIPT_NAME} --action force-sync --dry-run

  # Dry-run rotation in a specific region
  ${SCRIPT_NAME} --action rotate --region us-east-1 --dry-run
EOF
}

# ─────────────────────────────────────────────────────────────────────────────
# Argument Parsing
# ─────────────────────────────────────────────────────────────────────────────

ACTION=""
SECRET_NAME=""
REGION="${DEFAULT_REGION}"
DRY_RUN="false"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --action)
      ACTION="$2"
      shift 2
      ;;
    --secret-name)
      SECRET_NAME="$2"
      shift 2
      ;;
    --region)
      REGION="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN="true"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      log_error "Unknown option: $1"
      usage
      exit 1
      ;;
  esac
done

# Validate action
if [[ -z "${ACTION}" ]]; then
  log_error "Missing required --action parameter"
  usage
  exit 1
fi

valid_actions=("rotate" "status" "list" "verify" "force-sync")
if [[ ! " ${valid_actions[*]} " =~ " ${ACTION} " ]]; then
  log_error "Invalid action '${ACTION}'. Must be one of: ${valid_actions[*]}"
  exit 1
fi

# ─────────────────────────────────────────────────────────────────────────────
# Main
# ─────────────────────────────────────────────────────────────────────────────

main() {
  log_info "════════════════════════════════════════════════════════════════"
  log_info "MLOps Secret Rotation Manager"
  log_info "  Action:  ${ACTION}"
  log_info "  Region:  ${REGION}"
  log_info "  Secret:  ${SECRET_NAME:-all}"
  log_info "  Dry-Run: ${DRY_RUN}"
  log_info "════════════════════════════════════════════════════════════════"

  if [[ "${DRY_RUN}" == "true" ]]; then
    log_warn "DRY-RUN MODE: No changes will be made"
  fi

  # Validate AWS access
  validate_aws_permissions

  # Dispatch action
  case "${ACTION}" in
    rotate)
      do_rotate "${SECRET_NAME}"
      ;;
    status)
      do_status
      ;;
    list)
      do_list
      ;;
    verify)
      do_verify "${SECRET_NAME}"
      ;;
    force-sync)
      do_force_sync "${SECRET_NAME}"
      ;;
  esac
}

main
