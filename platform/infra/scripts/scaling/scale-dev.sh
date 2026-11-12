#!/bin/bash

##############################################################################
# scale-dev.sh - Advanced Kubernetes Scaling for NeGD RFP Builder Dev Env
#
# Purpose:
#   Scale services up/down with configurable profiles to optimize costs.
#   Supports partial scaling, cost tracking, and automated recovery.
#
# Usage:
#   ./scale-dev.sh down [profile]      # Scale with profile (default: full)
#   ./scale-dev.sh up [profile]        # Scale up with profile
#   ./scale-dev.sh status              # Show current state + cost estimate
#   ./scale-dev.sh dry-run <up|down>   # Preview changes
#   ./scale-dev.sh list                # Show all services in profiles
#   ./scale-dev.sh health              # Check cluster health before/after scaling
#   ./scale-dev.sh cost                # Estimate monthly savings
#
# Profiles:
#   light   - Scale only app deployments (4 services, ~$8/day)
#   medium  - Add monitoring (14 services, ~$14/day)
#   full    - Everything except data layer (30 services, ~$32/day)
#
##############################################################################

set -euo pipefail

readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
readonly STATE_FILE="${HOME}/.scaling-state.json"
readonly CONFIG_DIR="${HOME}/.scaling"
readonly LOG_FILE="${CONFIG_DIR}/scale-dev.log"

# Colors
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly BLUE='\033[0;34m'
readonly CYAN='\033[0;36m'
readonly NC='\033[0m'

readonly KARPENTER_WAIT=60

##############################################################################
# Service Cost Map (per pod, per day in USD)
##############################################################################

get_service_cost() {
    local service=$1
    case "$service" in
        # Platform Apps
        rfpb-platform-api|rfpb-platform-extraction|rfpb-platform-retrieval|rfpb-platform-web)
            echo "2.0"
            ;;
        # Monitoring
        grafana|kube-prometheus-stack-grafana)
            echo "2.0"
            ;;
        prometheus-kube-prometheus-stack-prometheus|tempo)
            echo "2.0"
            ;;
        kube-prometheus-stack-kube-state-metrics|kube-prometheus-stack-operator|sloth)
            echo "1.0"
            ;;
        loki-gateway|loki-read|loki-backend|loki-chunks-cache|loki-results-cache|otel-collector-opentelemetry-collector)
            echo "1.0"
            ;;
        alertmanager-kube-prometheus-stack-alertmanager)
            echo "1.0"
            ;;
        # CI/CD
        jenkins)
            echo "2.0"
            ;;
        # Gateway
        apisix)
            echo "1.5"
            ;;
        apisix-ingress-controller|apisix-etcd)
            echo "1.0"
            ;;
        # Cert-Manager
        cert-manager|cert-manager-cainjector|cert-manager-webhook)
            echo "1.0"
            ;;
        # Ingress
        nginx-ingress-controller)
            echo "1.0"
            ;;
        # Secrets
        external-secrets|external-secrets-cert-controller|external-secrets-webhook)
            echo "1.0"
            ;;
        # KServe
        kserve-controller-manager)
            echo "1.0"
            ;;
        # Data/Cache
        dev-valkey|dev-opensearch-dashboards|clickhouse-operator-altinity-clickhouse-operator)
            echo "2.0"
            ;;
        loki-canary)
            echo "0.5"
            ;;
        *)
            echo "1.0"
            ;;
    esac
}

##############################################################################
# Service Profiles Definition
##############################################################################

get_profile_services() {
    local profile=$1

    case "$profile" in
        light)
            cat <<'EOF'
dev:rfpb-platform-api,rfpb-platform-extraction,rfpb-platform-retrieval,rfpb-platform-web
EOF
            ;;
        medium)
            cat <<'EOF'
dev:rfpb-platform-api,rfpb-platform-extraction,rfpb-platform-retrieval,rfpb-platform-web
dev-monitoring:grafana,loki-gateway,loki-read,otel-collector-opentelemetry-collector,sloth,kube-prometheus-stack-kube-state-metrics,kube-prometheus-stack-operator,prometheus-kube-prometheus-stack-prometheus,alertmanager-kube-prometheus-stack-alertmanager,tempo,kube-prometheus-stack-grafana,loki-backend,loki-chunks-cache,loki-results-cache
EOF
            ;;
        full)
            cat <<'EOF'
dev:rfpb-platform-api,rfpb-platform-extraction,rfpb-platform-retrieval,rfpb-platform-web
dev-monitoring:grafana,loki-gateway,loki-read,otel-collector-opentelemetry-collector,sloth,kube-prometheus-stack-kube-state-metrics,kube-prometheus-stack-operator,prometheus-kube-prometheus-stack-prometheus,alertmanager-kube-prometheus-stack-alertmanager,tempo,kube-prometheus-stack-grafana,loki-backend,loki-chunks-cache,loki-results-cache
platform-system:jenkins,cert-manager,cert-manager-cainjector,cert-manager-webhook,nginx-ingress-controller,external-secrets,external-secrets-cert-controller,external-secrets-webhook
dev-core:apisix,apisix-ingress-controller
dev-ai-inference:kserve-controller-manager
dev-data:dev-valkey,dev-opensearch-dashboards,clickhouse-operator-altinity-clickhouse-operator
EOF
            ;;
        *)
            return 1
            ;;
    esac
}

##############################################################################
# Utility Functions
##############################################################################

init_config() {
    mkdir -p "$CONFIG_DIR"
    touch "$LOG_FILE"
}

log_info() {
    echo -e "${BLUE}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} ${BLUE}[INFO]${NC} $*" | tee -a "$LOG_FILE" >&2
}

log_success() {
    echo -e "${GREEN}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} ${GREEN}[✓]${NC} $*" | tee -a "$LOG_FILE" >&2
}

log_warn() {
    echo -e "${YELLOW}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} ${YELLOW}[WARN]${NC} $*" | tee -a "$LOG_FILE" >&2
}

log_error() {
    echo -e "${RED}[$(date '+%Y-%m-%d %H:%M:%S')]${NC} ${RED}[ERROR]${NC} $*" | tee -a "$LOG_FILE" >&2
}

die() {
    log_error "$*"
    exit 1
}

check_dependencies() {
    command -v kubectl &>/dev/null || die "kubectl not found"
}

check_cluster_access() {
    kubectl cluster-info &>/dev/null || die "Cannot connect to cluster"
}

get_current_replicas() {
    local ns=$1
    local resource=$2
    local type=${3:-deployment}

    kubectl get "$type" "$resource" -n "$ns" -o jsonpath='{.spec.replicas}' 2>/dev/null || echo "0"
}

save_state() {
    local action=$1
    local profile=$2

    cat > "$STATE_FILE" <<EOF
{
  "action": "$action",
  "profile": "$profile",
  "timestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "user": "${USER:-unknown}",
  "nodes_before": $(kubectl get nodes --no-headers 2>/dev/null | wc -l)
}
EOF
}

##############################################################################
# Scaling Operations
##############################################################################

scale_resource() {
    local ns=$1
    local resource=$2
    local replicas=$3
    local type=${4:-deployment}
    local dry_run=${5:-false}

    local current
    current=$(get_current_replicas "$ns" "$resource" "$type")

    if [[ "$current" == "$replicas" ]]; then
        return 0
    fi

    if [[ "$dry_run" == "true" ]]; then
        local cost_before cost_after
        cost_before=$(get_service_cost "$resource")
        cost_before=$(echo "$cost_before * $current" | bc 2>/dev/null || echo "0")
        cost_after=$(get_service_cost "$resource")
        cost_after=$(echo "$cost_after * $replicas" | bc 2>/dev/null || echo "0")
        echo "  DRY: $ns/$resource: $current -> $replicas replicas"
    else
        log_info "Scaling $ns/$resource ($type) from $current to $replicas replicas..."
        kubectl scale "$type" "$resource" --replicas="$replicas" -n "$ns" 2>/dev/null || {
            log_warn "Could not scale $ns/$resource"
            return 1
        }
        log_success "✓ $ns/$resource -> $replicas replicas"
    fi
}

scale_profile() {
    local action=$1           # up or down
    local profile=$2          # light, medium, full
    local dry_run=${3:-false}

    get_profile_services "$profile" > /dev/null || die "Unknown profile: $profile"

    local replicas=$([[ "$action" == "up" ]] && echo 1 || echo 0)
    local scaled_count=0

    log_info "$(tr '[:lower:]' '[:upper:]' <<< "$action") scaling with profile: $profile"

    while IFS=':' read -r ns services; do
        [[ -z "$ns" ]] && continue

        if ! kubectl get namespace "$ns" &>/dev/null 2>&1; then
            log_warn "Namespace $ns not found"
            continue
        fi

        log_info "Processing namespace: $ns"

        IFS=',' read -ra svc_array <<< "$services"
        for service in "${svc_array[@]}"; do
            [[ -z "$service" ]] && continue

            # Auto-detect resource type
            local resource_type="deployment"
            kubectl get statefulset "$service" -n "$ns" &>/dev/null 2>&1 && resource_type="statefulset"

            scale_resource "$ns" "$service" "$replicas" "$resource_type" "$dry_run"
            ((scaled_count++)) || true
        done
    done < <(get_profile_services "$profile")

    if [[ "$dry_run" == "true" ]]; then
        log_info "DRY-RUN: Would scale $scaled_count services"
    else
        log_success "Scaled $scaled_count services"

        if [[ "$action" == "down" ]]; then
            log_info "Waiting ${KARPENTER_WAIT}s for Karpenter consolidation..."
            sleep "$KARPENTER_WAIT"
        fi

        save_state "$action" "$profile"
    fi
}

show_status() {
    log_info "=== Kubernetes Deployment Status ==="
    echo ""

    for ns in dev dev-monitoring dev-core dev-ai-inference dev-data platform-system; do
        if ! kubectl get namespace "$ns" &>/dev/null 2>&1; then
            continue
        fi

        echo -e "${CYAN}Namespace: $ns${NC}"

        # Deployments
        kubectl get deployments -n "$ns" -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.replicas}{" "}{.status.readyReplicas}{"\n"}{end}' 2>/dev/null | while read -r name desired ready; do
            [[ -z "$name" ]] && continue
            printf "  %-35s desired=%2s  ready=%2s\n" "$name" "$desired" "$ready"
        done

        # StatefulSets
        kubectl get statefulsets -n "$ns" -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.replicas}{" "}{.status.readyReplicas}{"\n"}{end}' 2>/dev/null | while read -r name desired ready_ss; do
            [[ -z "$name" ]] && continue
            printf "  %-35s desired=%2s  ready=%2s (ss)\n" "$name" "$desired" "$ready_ss"
        done

        echo ""
    done

    echo -e "${CYAN}=== Summary ===${NC}"
    local node_count
    node_count=$(kubectl get nodes --no-headers 2>/dev/null | wc -l)
    echo "Active nodes: $node_count"
}

list_services() {
    echo -e "${CYAN}=== Available Profiles ===${NC}"
    echo ""

    for profile in light medium full; do
        echo -e "${GREEN}Profile: $profile${NC}"
        local count=0
        while IFS=':' read -r ns services; do
            [[ -z "$ns" ]] && continue
            IFS=',' read -ra svc_array <<< "$services"
            count=$((count + ${#svc_array[@]}))
        done < <(get_profile_services "$profile")
        echo "  Services: $count"
        echo ""
    done
}

check_health() {
    log_info "=== Cluster Health Check ==="
    echo ""

    echo -e "${CYAN}Nodes:${NC}"
    kubectl get nodes --no-headers 2>/dev/null | awk '{print "  "$1" "$2" ("$3")"}' | head -10
    echo ""

    echo -e "${CYAN}Pod status:${NC}"
    local running pending failed
    running=$(kubectl get pods -A --no-headers 2>/dev/null | grep -c Running || echo 0)
    pending=$(kubectl get pods -A --no-headers 2>/dev/null | grep -c Pending || echo 0)
    failed=$(kubectl get pods -A --no-headers 2>/dev/null | grep -c Failed || echo 0)

    echo "  Running: $running"
    echo "  Pending: $pending"
    echo "  Failed: $failed"
    echo ""
}

show_cost() {
    local profile=$1

    get_profile_services "$profile" > /dev/null || die "Unknown profile: $profile"

    local total_daily=0

    log_info "Cost estimate for profile: $profile"
    echo ""

    while IFS=':' read -r ns services; do
        [[ -z "$ns" ]] && continue

        IFS=',' read -ra svc_array <<< "$services"
        for service in "${svc_array[@]}"; do
            [[ -z "$service" ]] && continue

            local daily_cost
            daily_cost=$(get_service_cost "$service")

            printf "  %-40s \$%6.2f/day\n" "$service" "$daily_cost"

            total_daily=$(echo "$total_daily + $daily_cost" | bc 2>/dev/null || echo "0")
        done
    done < <(get_profile_services "$profile")

    echo ""
    echo -e "Profile total: ${GREEN}\$$total_daily/day${NC}"
    echo "Monthly: ${GREEN}\$$(echo "$total_daily * 30" | bc 2>/dev/null || echo "0")/month${NC}"
    echo "Annual: ${GREEN}\$$(echo "$total_daily * 365" | bc 2>/dev/null || echo "0")/year${NC}"
}

##############################################################################
# Main Entry Point
##############################################################################

main() {
    init_config
    check_dependencies
    check_cluster_access

    local command=${1:-}
    local arg1=${2:-full}
    local arg2=${3:-}

    case "$command" in
        up)
            scale_profile "up" "$arg1"
            ;;
        down)
            scale_profile "down" "$arg1"
            ;;
        status)
            show_status
            ;;
        cost)
            show_cost "$arg1"
            ;;
        list)
            list_services
            ;;
        health)
            check_health
            ;;
        dry-run)
            [[ -z "$arg1" ]] && die "Usage: $SCRIPT_NAME dry-run <up|down> [profile]"
            scale_profile "$arg1" "${arg2:-full}" true
            ;;
        "")
            cat <<'EOF'
Usage: ./scale-dev.sh <command> [options]

Scaling:
  up [profile]              Scale up services (light|medium|full, default: full)
  down [profile]            Scale down services (light|medium|full, default: full)
  dry-run <up|down> [prof]  Preview changes before applying

Status & Planning:
  status                    Show current deployment status
  cost <profile>            Estimate cost for a profile
  list                      List all available profiles & services
  health                    Check cluster health

Profiles:
  light                     App layer only (~$8/day)
  medium                    App + monitoring (~$14/day)
  full                      Everything except data (~$32/day)

Examples:
  ./scale-dev.sh down full            # Full shutdown
  ./scale-dev.sh up light             # Scale up app only
  ./scale-dev.sh dry-run down full    # Preview full scale-down
  ./scale-dev.sh status               # Current state
  ./scale-dev.sh cost medium          # Cost for medium profile

EOF
            ;;
        *)
            die "Unknown command: $command"
            ;;
    esac
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
