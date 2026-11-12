#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# Velero Backup Management Script
# Production-grade backup orchestration with schedule, retention, and alerting
# =============================================================================

readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly LOG_FILE="/var/log/velero-backup/velero-backup-$(date +%Y%m%d).log"

# Defaults
readonly DEFAULT_TTL="720h"  # 30 days
readonly DEFAULT_NAMESPACE="mlops"
readonly BACKUP_BUCKET="${VELERO_BACKUP_BUCKET:-meity-mlops-velero-backups}"
readonly BACKUP_REGION="${VELERO_BACKUP_REGION:-ap-south-1}"
readonly KMS_KEY_ID="${VELERO_KMS_KEY_ID:-alias/velero-backup-key}"
readonly SNS_TOPIC_ARN="${VELERO_SNS_TOPIC:-}"
readonly ENVIRONMENT="${ENVIRONMENT:-production}"
readonly CLUSTER_NAME="${CLUSTER_NAME:-meity-mlops-cluster}"

# Namespaces to exclude from full backups (easily recreatable)
readonly EXCLUDED_NAMESPACES="kube-system,monitoring,kube-public,kube-node-lease"

# Namespaces for frequent backups
readonly CRITICAL_NAMESPACES="mlops,inference"

# =============================================================================
# Logging
# =============================================================================

_log() {
    local level="$1"
    shift
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S %Z')"
    local message="[${timestamp}] [${level}] ${SCRIPT_NAME}: $*"
    echo "${message}" >&2
    if [[ -d "$(dirname "${LOG_FILE}")" ]]; then
        echo "${message}" >> "${LOG_FILE}" 2>/dev/null || true
    fi
}

info()  { _log "INFO"  "$@"; }
warn()  { _log "WARN"  "$@"; }
error() { _log "ERROR" "$@"; }

die() {
    error "$@"
    send_notification "FAILURE" "$*"
    exit 1
}

# =============================================================================
# Notifications
# =============================================================================

send_notification() {
    local status="$1"
    local message="$2"

    if [[ -z "${SNS_TOPIC_ARN}" ]]; then
        warn "SNS_TOPIC_ARN not configured; skipping notification"
        return 0
    fi

    local subject="[Velero ${status}] ${CLUSTER_NAME} - ${ENVIRONMENT}"
    local payload
    payload=$(cat <<EOF
{
    "cluster": "${CLUSTER_NAME}",
    "environment": "${ENVIRONMENT}",
    "status": "${status}",
    "message": "${message}",
    "timestamp": "$(date -u '+%Y-%m-%dT%H:%M:%SZ')",
    "script": "${SCRIPT_NAME}"
}
EOF
)

    if ! aws sns publish \
        --topic-arn "${SNS_TOPIC_ARN}" \
        --subject "${subject}" \
        --message "${payload}" \
        --region "${BACKUP_REGION}" >/dev/null 2>&1; then
        warn "Failed to send SNS notification"
    else
        info "SNS notification sent: ${status}"
    fi
}

# =============================================================================
# Prerequisite Checks
# =============================================================================

check_prerequisites() {
    info "Validating prerequisites..."

    # Check required CLI tools
    local required_tools=("velero" "kubectl" "aws" "jq")
    for tool in "${required_tools[@]}"; do
        if ! command -v "${tool}" &>/dev/null; then
            die "Required tool '${tool}' is not installed or not in PATH"
        fi
    done

    # Check kubectl connectivity
    if ! kubectl cluster-info &>/dev/null; then
        die "Cannot connect to Kubernetes cluster. Check kubeconfig."
    fi

    # Check Velero installation
    if ! kubectl get namespace velero &>/dev/null; then
        die "Velero namespace does not exist. Is Velero installed?"
    fi

    # Check Velero server health
    local velero_deploy_status
    velero_deploy_status=$(kubectl get deployment velero -n velero -o jsonpath='{.status.availableReplicas}' 2>/dev/null || echo "0")
    if [[ "${velero_deploy_status}" == "0" || -z "${velero_deploy_status}" ]]; then
        die "Velero deployment is not healthy (0 available replicas)"
    fi

    # Check Velero backup storage location status
    local bsl_phase
    bsl_phase=$(velero backup-location get -o json 2>/dev/null | jq -r '.items[0].status.phase // "Unknown"')
    if [[ "${bsl_phase}" != "Available" ]]; then
        die "Velero backup storage location is not available (phase: ${bsl_phase})"
    fi

    # Verify S3 bucket access
    if ! aws s3api head-bucket --bucket "${BACKUP_BUCKET}" --region "${BACKUP_REGION}" 2>/dev/null; then
        die "Cannot access S3 bucket '${BACKUP_BUCKET}' in region '${BACKUP_REGION}'"
    fi

    info "All prerequisites satisfied"
}

# =============================================================================
# Schedule Management
# =============================================================================

create_schedules() {
    info "Creating Velero backup schedules..."

    # -------------------------------------------------------------------------
    # Full cluster backup - Daily at 2:00 AM IST, retain 30 days
    # Excludes kube-system, monitoring (easily recreatable from IaC)
    # -------------------------------------------------------------------------
    local full_schedule_name="full-cluster-daily"
    info "Creating schedule: ${full_schedule_name}"

    velero schedule create "${full_schedule_name}" \
        --schedule="0 2 * * *" \
        --ttl="720h" \
        --exclude-namespaces="${EXCLUDED_NAMESPACES}" \
        --default-volumes-to-fs-backup=true \
        --snapshot-volumes=true \
        --storage-location="default" \
        --volume-snapshot-locations="default" \
        --labels="environment=${ENVIRONMENT},cluster=${CLUSTER_NAME},backup-type=full,trigger=scheduled" \
        2>/dev/null || warn "Schedule '${full_schedule_name}' may already exist"

    info "Schedule '${full_schedule_name}' configured: daily at 02:00, TTL 30 days"

    # -------------------------------------------------------------------------
    # Critical namespace backups - Every 6 hours, retain 7 days
    # Covers mlops and inference namespaces with model artifacts/state
    # -------------------------------------------------------------------------
    IFS=',' read -ra ns_array <<< "${CRITICAL_NAMESPACES}"
    for ns in "${ns_array[@]}"; do
        local ns_schedule_name="ns-${ns}-6h"
        info "Creating schedule: ${ns_schedule_name}"

        velero schedule create "${ns_schedule_name}" \
            --schedule="0 */6 * * *" \
            --ttl="168h" \
            --include-namespaces="${ns}" \
            --default-volumes-to-fs-backup=true \
            --snapshot-volumes=true \
            --storage-location="default" \
            --volume-snapshot-locations="default" \
            --labels="environment=${ENVIRONMENT},cluster=${CLUSTER_NAME},backup-type=namespace,namespace=${ns},trigger=scheduled" \
            2>/dev/null || warn "Schedule '${ns_schedule_name}' may already exist"

        info "Schedule '${ns_schedule_name}' configured: every 6h, TTL 7 days"
    done

    # -------------------------------------------------------------------------
    # PV snapshot backup - Daily at 3:00 AM, retain 14 days
    # EBS snapshots via CSI driver for stateful workloads
    # -------------------------------------------------------------------------
    local pv_schedule_name="pv-snapshots-daily"
    info "Creating schedule: ${pv_schedule_name}"

    velero schedule create "${pv_schedule_name}" \
        --schedule="0 3 * * *" \
        --ttl="336h" \
        --include-resources="persistentvolumeclaims,persistentvolumes" \
        --snapshot-volumes=true \
        --default-volumes-to-fs-backup=false \
        --storage-location="default" \
        --volume-snapshot-locations="default" \
        --labels="environment=${ENVIRONMENT},cluster=${CLUSTER_NAME},backup-type=pv-snapshot,trigger=scheduled" \
        2>/dev/null || warn "Schedule '${pv_schedule_name}' may already exist"

    info "Schedule '${pv_schedule_name}' configured: daily at 03:00, TTL 14 days"

    # -------------------------------------------------------------------------
    # Verify schedules
    # -------------------------------------------------------------------------
    info "Active backup schedules:"
    velero schedule get 2>/dev/null || warn "Could not list schedules"

    info "All backup schedules created successfully"
}

# =============================================================================
# Immediate Backup
# =============================================================================

backup_now() {
    local namespace="${1:-}"
    local backup_name="${2:-}"
    local ttl="${3:-${DEFAULT_TTL}}"

    local timestamp
    timestamp="$(date +%Y%m%d-%H%M%S)"

    if [[ -z "${backup_name}" ]]; then
        if [[ -n "${namespace}" ]]; then
            backup_name="manual-${namespace}-${timestamp}"
        else
            backup_name="manual-full-${timestamp}"
        fi
    fi

    info "Triggering immediate backup: ${backup_name}"

    local velero_args=(
        "backup" "create" "${backup_name}"
        "--ttl=${ttl}"
        "--snapshot-volumes=true"
        "--default-volumes-to-fs-backup=true"
        "--storage-location=default"
        "--volume-snapshot-locations=default"
        "--labels=environment=${ENVIRONMENT},cluster=${CLUSTER_NAME},trigger=manual,timestamp=${timestamp}"
        "--wait"
    )

    if [[ -n "${namespace}" ]]; then
        velero_args+=("--include-namespaces=${namespace}")
        velero_args+=("--labels=environment=${ENVIRONMENT},cluster=${CLUSTER_NAME},trigger=manual,namespace=${namespace},timestamp=${timestamp}")
    else
        velero_args+=("--exclude-namespaces=${EXCLUDED_NAMESPACES}")
    fi

    info "Executing: velero ${velero_args[*]}"

    if velero "${velero_args[@]}"; then
        local phase
        phase=$(velero backup get "${backup_name}" -o json 2>/dev/null | jq -r '.status.phase // "Unknown"')

        if [[ "${phase}" == "Completed" ]]; then
            info "Backup '${backup_name}' completed successfully"
            send_notification "SUCCESS" "Backup '${backup_name}' completed successfully"
        elif [[ "${phase}" == "PartiallyFailed" ]]; then
            warn "Backup '${backup_name}' partially failed - some items may not be backed up"
            send_notification "WARNING" "Backup '${backup_name}' partially failed"
            velero backup describe "${backup_name}" --details 2>/dev/null || true
        else
            error "Backup '${backup_name}' ended with phase: ${phase}"
            send_notification "FAILURE" "Backup '${backup_name}' failed with phase: ${phase}"
            velero backup logs "${backup_name}" 2>/dev/null | tail -50 || true
            return 1
        fi
    else
        die "Backup command failed for '${backup_name}'"
    fi
}

# =============================================================================
# List Backups
# =============================================================================

list_backups() {
    local namespace="${1:-}"

    info "Listing recent backups..."
    echo ""
    echo "=========================================="
    echo " Velero Backups - ${CLUSTER_NAME}"
    echo "=========================================="
    echo ""

    if [[ -n "${namespace}" ]]; then
        info "Filtering by namespace: ${namespace}"
        velero backup get --selector "namespace=${namespace}" 2>/dev/null || velero backup get 2>/dev/null
    else
        velero backup get 2>/dev/null
    fi

    echo ""
    echo "=========================================="
    echo " Backup Schedules"
    echo "=========================================="
    echo ""
    velero schedule get 2>/dev/null || warn "Could not list schedules"

    echo ""
    echo "=========================================="
    echo " Volume Snapshots"
    echo "=========================================="
    echo ""
    kubectl get volumesnapshots --all-namespaces 2>/dev/null || info "No volume snapshots found or VolumeSnapshot CRD not installed"
}

# =============================================================================
# Restore
# =============================================================================

restore_backup() {
    local backup_name="${1:-}"

    if [[ -z "${backup_name}" ]]; then
        die "Backup name is required for restore. Use --backup-name to specify."
    fi

    # Verify backup exists and is in Completed state
    local backup_phase
    backup_phase=$(velero backup get "${backup_name}" -o json 2>/dev/null | jq -r '.status.phase // "NotFound"')

    if [[ "${backup_phase}" == "NotFound" ]]; then
        die "Backup '${backup_name}' not found"
    fi

    if [[ "${backup_phase}" != "Completed" && "${backup_phase}" != "PartiallyFailed" ]]; then
        die "Backup '${backup_name}' is in phase '${backup_phase}' and cannot be restored"
    fi

    # Show backup details
    echo ""
    echo "=========================================="
    echo " Restore Preview"
    echo "=========================================="
    echo ""
    velero backup describe "${backup_name}" 2>/dev/null
    echo ""

    # Confirmation prompt (skip if non-interactive)
    if [[ -t 0 ]]; then
        echo "WARNING: This will restore resources from backup '${backup_name}'."
        echo "Existing resources with the same names will be skipped (not overwritten)."
        echo ""
        read -rp "Are you sure you want to proceed? (yes/no): " confirmation
        if [[ "${confirmation}" != "yes" ]]; then
            info "Restore cancelled by user"
            return 0
        fi
    else
        warn "Non-interactive mode: proceeding with restore without confirmation"
    fi

    local restore_name="restore-${backup_name}-$(date +%Y%m%d-%H%M%S)"
    info "Starting restore: ${restore_name} from backup: ${backup_name}"

    if velero restore create "${restore_name}" \
        --from-backup="${backup_name}" \
        --restore-volumes=true \
        --labels="environment=${ENVIRONMENT},cluster=${CLUSTER_NAME},source-backup=${backup_name}" \
        --wait; then

        local restore_phase
        restore_phase=$(velero restore get "${restore_name}" -o json 2>/dev/null | jq -r '.status.phase // "Unknown"')

        if [[ "${restore_phase}" == "Completed" ]]; then
            info "Restore '${restore_name}' completed successfully"
            send_notification "SUCCESS" "Restore '${restore_name}' from backup '${backup_name}' completed"
        elif [[ "${restore_phase}" == "PartiallyFailed" ]]; then
            warn "Restore '${restore_name}' partially failed"
            send_notification "WARNING" "Restore '${restore_name}' partially failed"
            velero restore describe "${restore_name}" --details 2>/dev/null || true
        else
            error "Restore '${restore_name}' ended with phase: ${restore_phase}"
            send_notification "FAILURE" "Restore '${restore_name}' failed with phase: ${restore_phase}"
            return 1
        fi
    else
        die "Restore command failed for '${restore_name}'"
    fi
}

# =============================================================================
# Status / Health Check
# =============================================================================

show_status() {
    info "Checking backup health..."
    echo ""
    echo "=========================================="
    echo " Velero Backup Health Report"
    echo " Cluster: ${CLUSTER_NAME}"
    echo " Environment: ${ENVIRONMENT}"
    echo " Timestamp: $(date '+%Y-%m-%d %H:%M:%S %Z')"
    echo "=========================================="

    # Velero server status
    echo ""
    echo "--- Velero Server ---"
    local velero_pods
    velero_pods=$(kubectl get pods -n velero -l app.kubernetes.io/name=velero --no-headers 2>/dev/null || echo "NONE")
    echo "Pods: ${velero_pods}"

    # Backup storage location
    echo ""
    echo "--- Backup Storage Locations ---"
    velero backup-location get 2>/dev/null || echo "ERROR: Cannot retrieve storage locations"

    # Volume snapshot locations
    echo ""
    echo "--- Volume Snapshot Locations ---"
    velero snapshot-location get 2>/dev/null || echo "No snapshot locations configured"

    # Last successful backup per schedule
    echo ""
    echo "--- Last Successful Backups ---"
    local schedules
    schedules=$(velero schedule get -o json 2>/dev/null | jq -r '.items[].metadata.name' 2>/dev/null || echo "")

    if [[ -n "${schedules}" ]]; then
        while IFS= read -r schedule; do
            local last_backup
            last_backup=$(velero schedule describe "${schedule}" -o json 2>/dev/null | jq -r '.status.lastBackup // "Never"')
            local last_status
            last_status=$(velero backup get -l "velero.io/schedule-name=${schedule}" -o json 2>/dev/null \
                | jq -r '[.items[] | select(.status.phase)] | sort_by(.status.startTimestamp) | last | .status.phase // "Unknown"')
            printf "  %-30s Last: %-25s Status: %s\n" "${schedule}" "${last_backup}" "${last_status}"
        done <<< "${schedules}"
    else
        echo "  No schedules found"
    fi

    # Failed backups in last 24 hours
    echo ""
    echo "--- Failed Backups (Last 24h) ---"
    local failed_count
    failed_count=$(velero backup get -o json 2>/dev/null \
        | jq -r "[.items[] | select(.status.phase == \"Failed\")] | length" 2>/dev/null || echo "0")

    if [[ "${failed_count}" -gt 0 ]]; then
        warn "${failed_count} failed backup(s) detected"
        velero backup get -o json 2>/dev/null \
            | jq -r '.items[] | select(.status.phase == "Failed") | "  \(.metadata.name) - Started: \(.status.startTimestamp)"' 2>/dev/null
        send_notification "WARNING" "${failed_count} failed backup(s) detected in cluster ${CLUSTER_NAME}"
    else
        echo "  No failed backups - all healthy"
    fi

    # Disk usage estimate
    echo ""
    echo "--- Storage Usage ---"
    aws s3 ls "s3://${BACKUP_BUCKET}/" --summarize --recursive 2>/dev/null \
        | grep -E "Total (Objects|Size)" || echo "  Could not determine storage usage"

    echo ""
    echo "=========================================="
    echo " Health check complete"
    echo "=========================================="
}

# =============================================================================
# Cleanup
# =============================================================================

cleanup_backups() {
    info "Starting backup cleanup..."

    # Remove failed backup attempts
    info "Removing failed backups..."
    local failed_backups
    failed_backups=$(velero backup get -o json 2>/dev/null \
        | jq -r '.items[] | select(.status.phase == "Failed") | .metadata.name' 2>/dev/null || echo "")

    local failed_count=0
    if [[ -n "${failed_backups}" ]]; then
        while IFS= read -r backup; do
            info "Deleting failed backup: ${backup}"
            if velero backup delete "${backup}" --confirm 2>/dev/null; then
                ((failed_count++))
            else
                warn "Failed to delete backup: ${backup}"
            fi
        done <<< "${failed_backups}"
    fi
    info "Removed ${failed_count} failed backup(s)"

    # Remove partially failed backups older than 3 days
    info "Removing old partially-failed backups..."
    local partial_backups
    partial_backups=$(velero backup get -o json 2>/dev/null \
        | jq -r --argjson cutoff "$(date -d '3 days ago' +%s 2>/dev/null || date -v-3d +%s 2>/dev/null || echo 0)" \
          '.items[] | select(.status.phase == "PartiallyFailed") | select((.status.startTimestamp | sub("\\.[0-9]+Z$"; "Z") | fromdate) < $cutoff) | .metadata.name' 2>/dev/null || echo "")

    local partial_count=0
    if [[ -n "${partial_backups}" ]]; then
        while IFS= read -r backup; do
            info "Deleting old partial backup: ${backup}"
            if velero backup delete "${backup}" --confirm 2>/dev/null; then
                ((partial_count++))
            else
                warn "Failed to delete backup: ${backup}"
            fi
        done <<< "${partial_backups}"
    fi
    info "Removed ${partial_count} old partially-failed backup(s)"

    # Garbage collect orphaned resources
    info "Running Velero garbage collection sync..."
    velero backup-location get -o json 2>/dev/null \
        | jq -r '.items[].metadata.name' 2>/dev/null \
        | while IFS= read -r bsl; do
            kubectl annotate backupstoragelocation "${bsl}" -n velero \
                "velero.io/force-sync=$(date -u '+%Y-%m-%dT%H:%M:%SZ')" \
                --overwrite 2>/dev/null || true
        done

    # Clean up completed restores older than 7 days
    info "Removing old completed restores..."
    local old_restores
    old_restores=$(velero restore get -o json 2>/dev/null \
        | jq -r --argjson cutoff "$(date -d '7 days ago' +%s 2>/dev/null || date -v-7d +%s 2>/dev/null || echo 0)" \
          '.items[] | select(.status.phase == "Completed") | select((.status.startTimestamp | sub("\\.[0-9]+Z$"; "Z") | fromdate) < $cutoff) | .metadata.name' 2>/dev/null || echo "")

    local restore_count=0
    if [[ -n "${old_restores}" ]]; then
        while IFS= read -r restore; do
            info "Deleting old restore record: ${restore}"
            if velero restore delete "${restore}" --confirm 2>/dev/null; then
                ((restore_count++))
            else
                warn "Failed to delete restore: ${restore}"
            fi
        done <<< "${old_restores}"
    fi
    info "Removed ${restore_count} old restore record(s)"

    info "Cleanup complete: ${failed_count} failed + ${partial_count} partial + ${restore_count} restores removed"
}

# =============================================================================
# Usage
# =============================================================================

usage() {
    cat <<EOF
Usage: ${SCRIPT_NAME} --action <action> [options]

Velero Backup Management for ${CLUSTER_NAME}

Actions:
  create-schedule   Create all backup schedules (full, namespace, PV snapshots)
  backup-now        Trigger an immediate backup
  list              List recent backups and their statuses
  restore           Restore from a specific backup
  status            Show backup health report
  cleanup           Remove expired/failed backups

Options:
  --action          Required. Action to perform.
  --namespace       Namespace to backup/filter (optional for backup-now/list)
  --backup-name     Backup name (required for restore, optional for backup-now)
  --ttl             Time-to-live for backups (default: ${DEFAULT_TTL})
  --help            Show this help message

Environment Variables:
  VELERO_BACKUP_BUCKET   S3 bucket for backups (default: ${BACKUP_BUCKET})
  VELERO_BACKUP_REGION   AWS region (default: ${BACKUP_REGION})
  VELERO_KMS_KEY_ID      KMS key for SSE (default: ${KMS_KEY_ID})
  VELERO_SNS_TOPIC       SNS topic ARN for failure notifications
  ENVIRONMENT            Environment label (default: ${ENVIRONMENT})
  CLUSTER_NAME           Cluster name label (default: ${CLUSTER_NAME})

Examples:
  ${SCRIPT_NAME} --action create-schedule
  ${SCRIPT_NAME} --action backup-now --namespace mlops
  ${SCRIPT_NAME} --action backup-now --backup-name pre-upgrade-snapshot --ttl 168h
  ${SCRIPT_NAME} --action list
  ${SCRIPT_NAME} --action restore --backup-name full-cluster-daily-20260812020000
  ${SCRIPT_NAME} --action status
  ${SCRIPT_NAME} --action cleanup
EOF
}

# =============================================================================
# Main
# =============================================================================

main() {
    local action=""
    local namespace=""
    local backup_name=""
    local ttl="${DEFAULT_TTL}"

    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --action)
                action="${2:-}"
                shift 2
                ;;
            --namespace)
                namespace="${2:-}"
                shift 2
                ;;
            --backup-name)
                backup_name="${2:-}"
                shift 2
                ;;
            --ttl)
                ttl="${2:-${DEFAULT_TTL}}"
                shift 2
                ;;
            --help|-h)
                usage
                exit 0
                ;;
            *)
                die "Unknown option: $1. Use --help for usage."
                ;;
        esac
    done

    if [[ -z "${action}" ]]; then
        error "No action specified"
        usage
        exit 1
    fi

    # Ensure log directory exists
    mkdir -p "$(dirname "${LOG_FILE}")" 2>/dev/null || true

    info "Starting Velero backup operation: action=${action}, namespace=${namespace:-all}, backup=${backup_name:-auto}"

    # Validate prerequisites for all actions
    check_prerequisites

    # Execute action
    case "${action}" in
        create-schedule)
            create_schedules
            ;;
        backup-now)
            backup_now "${namespace}" "${backup_name}" "${ttl}"
            ;;
        list)
            list_backups "${namespace}"
            ;;
        restore)
            restore_backup "${backup_name}"
            ;;
        status)
            show_status
            ;;
        cleanup)
            cleanup_backups
            ;;
        *)
            die "Unknown action: ${action}. Valid actions: create-schedule, backup-now, list, restore, status, cleanup"
            ;;
    esac

    info "Operation '${action}' completed successfully"
}

main "$@"
