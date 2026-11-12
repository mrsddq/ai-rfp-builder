#!/usr/bin/env bash
# ==============================================================================
# bootstrap-cluster.sh
# ==============================================================================
# Production bootstrap script for the MeitY MLOps EKS cluster.
#
# This script provisions all foundational platform components on a fresh EKS
# cluster including service mesh, GPU operator, model serving infrastructure,
# monitoring stack, secrets management, and network policies.
#
# Prerequisites:
#   - AWS CLI v2 configured with appropriate IAM permissions
#   - kubectl (>= 1.27)
#   - helm (>= 3.12)
#   - eksctl (>= 0.150)
#   - An existing EKS cluster (created via Terraform or eksctl)
#
# Usage:
#   ./bootstrap-cluster.sh \
#     --cluster-name meity-mlops-prod \
#     --region ap-south-1 \
#     --environment prod
#
# Idempotency:
#   Every step checks whether the resource already exists before creating it.
#   The script can be safely re-run without side effects.
#
# Error handling:
#   On failure the script logs the failing step and exits. Partial state is
#   left in place (all steps are independently idempotent) so you can fix
#   the issue and re-run.
# ==============================================================================

set -euo pipefail

# ==============================================================================
# Configuration defaults
# ==============================================================================
readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Helm chart versions - pin for reproducibility
readonly CERT_MANAGER_VERSION="v1.14.5"
readonly GPU_OPERATOR_VERSION="v24.3.0"
readonly KSERVE_VERSION="v0.13.0"
readonly ISTIO_VERSION="1.21.2"
readonly KUBE_PROMETHEUS_VERSION="58.2.2"
readonly EXTERNAL_SECRETS_VERSION="0.9.16"

# Namespaces to create
readonly NAMESPACES=(
  "mlops"
  "inference"
  "monitoring"
  "data-pipeline"
  "guardrails"
  "vector-db"
)

# IRSA service accounts (format: "sa-name:namespace")
readonly IRSA_SERVICES=(
  "mlflow:mlops"
  "kserve:inference"
  "drift-monitor:monitoring"
)

# ==============================================================================
# Logging functions
# ==============================================================================
_log() {
  local level="$1"
  shift
  local timestamp
  timestamp="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
  echo "[${timestamp}] [${level}] $*" >&2
}

info()  { _log "INFO"  "$@"; }
warn()  { _log "WARN"  "$@"; }
error() { _log "ERROR" "$@"; }

# ==============================================================================
# Utility functions
# ==============================================================================
die() {
  error "$@"
  exit 1
}

step_banner() {
  local step_num="$1"
  local description="$2"
  echo "" >&2
  info "============================================================"
  info "STEP ${step_num}: ${description}"
  info "============================================================"
}

command_exists() {
  command -v "$1" &>/dev/null
}

helm_release_exists() {
  local release="$1"
  local namespace="$2"
  helm status "${release}" -n "${namespace}" &>/dev/null 2>&1
}

namespace_exists() {
  kubectl get namespace "$1" &>/dev/null 2>&1
}

# ==============================================================================
# Parameter parsing
# ==============================================================================
CLUSTER_NAME=""
REGION=""
ENVIRONMENT=""

usage() {
  cat <<EOF
Usage: ${SCRIPT_NAME} --cluster-name NAME --region REGION --environment ENV

Bootstrap a fresh EKS cluster for the MeitY MLOps platform.

Required arguments:
  --cluster-name    Name of the EKS cluster
  --region          AWS region (e.g., ap-south-1)
  --environment     Deployment environment: dev, uat, or prod

Options:
  --help, -h        Show this help message

Examples:
  ${SCRIPT_NAME} --cluster-name meity-mlops-prod --region ap-south-1 --environment prod
  ${SCRIPT_NAME} --cluster-name meity-mlops-dev --region ap-south-1 --environment dev
EOF
  exit 0
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --cluster-name)
        CLUSTER_NAME="${2:-}"
        shift 2
        ;;
      --region)
        REGION="${2:-}"
        shift 2
        ;;
      --environment)
        ENVIRONMENT="${2:-}"
        shift 2
        ;;
      --help|-h)
        usage
        ;;
      *)
        die "Unknown argument: $1. Use --help for usage."
        ;;
    esac
  done

  # Validate required parameters
  [[ -z "${CLUSTER_NAME}" ]] && die "Missing required parameter: --cluster-name"
  [[ -z "${REGION}" ]]       && die "Missing required parameter: --region"
  [[ -z "${ENVIRONMENT}" ]]  && die "Missing required parameter: --environment"

  # Validate environment value
  case "${ENVIRONMENT}" in
    dev|uat|prod) ;;
    *) die "Invalid environment '${ENVIRONMENT}'. Must be one of: dev, uat, prod" ;;
  esac
}

# ==============================================================================
# Prerequisite checks
# ==============================================================================
check_prerequisites() {
  info "Checking prerequisites..."

  local missing=()
  for cmd in kubectl helm aws eksctl; do
    if ! command_exists "${cmd}"; then
      missing+=("${cmd}")
    fi
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    die "Missing required tools: ${missing[*]}. Please install them before running this script."
  fi

  # Log detected versions
  info "  kubectl: $(kubectl version --client --short 2>/dev/null || kubectl version --client -o json 2>/dev/null | grep -o '"gitVersion":"[^"]*"' | head -1)"
  info "  helm: $(helm version --short 2>/dev/null | head -1)"
  info "  aws: $(aws --version 2>&1 | awk '{print $1}')"
  info "  eksctl: $(eksctl version 2>/dev/null)"

  info "All prerequisites satisfied."
}

# ==============================================================================
# Step 1: Verify AWS credentials and cluster access
# ==============================================================================
verify_cluster_access() {
  step_banner 1 "Verify AWS credentials and cluster access"

  info "Verifying AWS credentials..."
  local caller_identity
  caller_identity="$(aws sts get-caller-identity --output json 2>/dev/null)" \
    || die "AWS credentials are not configured or have expired. Run 'aws configure' or refresh your session."

  local account_id
  account_id="$(echo "${caller_identity}" | grep -o '"Account": "[^"]*"' | cut -d'"' -f4)"
  info "  AWS Account: ${account_id}"

  info "Updating kubeconfig for cluster '${CLUSTER_NAME}' in region '${REGION}'..."
  aws eks update-kubeconfig \
    --name "${CLUSTER_NAME}" \
    --region "${REGION}" \
    --alias "${CLUSTER_NAME}" \
    || die "Failed to update kubeconfig. Verify the cluster exists and you have access."

  info "Verifying cluster connectivity..."
  kubectl cluster-info &>/dev/null \
    || die "Cannot connect to the Kubernetes cluster. Check your kubeconfig and network."

  local node_count
  node_count="$(kubectl get nodes --no-headers 2>/dev/null | wc -l | tr -d ' ')"
  info "  Cluster nodes: ${node_count}"

  [[ "${node_count}" -eq 0 ]] && die "Cluster has no nodes. Ensure node groups are provisioned."

  info "Cluster access verified successfully."
}

# ==============================================================================
# Step 2: Create namespaces
# ==============================================================================
create_namespaces() {
  step_banner 2 "Create namespaces"

  for ns in "${NAMESPACES[@]}"; do
    if namespace_exists "${ns}"; then
      info "  Namespace '${ns}' already exists - skipping."
    else
      info "  Creating namespace '${ns}'..."
      kubectl create namespace "${ns}"
      kubectl label namespace "${ns}" \
        environment="${ENVIRONMENT}" \
        managed-by="bootstrap-script" \
        part-of="meity-mlops" \
        --overwrite
    fi
  done

  info "All namespaces are ready."
}

# ==============================================================================
# Step 3: Install cert-manager
# ==============================================================================
install_cert_manager() {
  step_banner 3 "Install cert-manager (${CERT_MANAGER_VERSION})"

  if helm_release_exists "cert-manager" "cert-manager"; then
    info "cert-manager is already installed - skipping."
    return 0
  fi

  info "Adding Jetstack Helm repository..."
  helm repo add jetstack https://charts.jetstack.io --force-update
  helm repo update jetstack

  info "Installing cert-manager with CRDs..."
  kubectl create namespace cert-manager 2>/dev/null || true

  helm install cert-manager jetstack/cert-manager \
    --namespace cert-manager \
    --version "${CERT_MANAGER_VERSION}" \
    --set installCRDs=true \
    --set global.leaderElection.namespace=cert-manager \
    --set replicaCount=2 \
    --set webhook.replicaCount=2 \
    --wait \
    --timeout 5m

  # Wait for webhook to be ready
  info "Waiting for cert-manager webhook to be ready..."
  kubectl wait --for=condition=Available deployment/cert-manager-webhook \
    -n cert-manager --timeout=120s

  info "cert-manager installed successfully."
}

# ==============================================================================
# Step 4: Install NVIDIA GPU Operator
# ==============================================================================
install_gpu_operator() {
  step_banner 4 "Install NVIDIA GPU Operator (${GPU_OPERATOR_VERSION})"

  if helm_release_exists "gpu-operator" "gpu-operator"; then
    info "NVIDIA GPU Operator is already installed - skipping."
    return 0
  fi

  info "Adding NVIDIA Helm repository..."
  helm repo add nvidia https://helm.ngc.nvidia.com/nvidia --force-update
  helm repo update nvidia

  info "Installing NVIDIA GPU Operator..."
  kubectl create namespace gpu-operator 2>/dev/null || true

  helm install gpu-operator nvidia/gpu-operator \
    --namespace gpu-operator \
    --version "${GPU_OPERATOR_VERSION}" \
    --set driver.enabled=true \
    --set toolkit.enabled=true \
    --set devicePlugin.enabled=true \
    --set dcgmExporter.enabled=true \
    --set mig.strategy=single \
    --set operator.defaultRuntime=containerd \
    --wait \
    --timeout 10m

  info "NVIDIA GPU Operator installed successfully."
}

# ==============================================================================
# Step 5: Setup IRSA (IAM Roles for Service Accounts)
# ==============================================================================
setup_irsa() {
  step_banner 5 "Setup IRSA for key services"

  local account_id
  account_id="$(aws sts get-caller-identity --query Account --output text)"

  local oidc_provider
  oidc_provider="$(aws eks describe-cluster \
    --name "${CLUSTER_NAME}" \
    --region "${REGION}" \
    --query 'cluster.identity.oidc.issuer' \
    --output text | sed 's|https://||')"

  if [[ -z "${oidc_provider}" ]]; then
    die "OIDC provider not found for cluster. Ensure OIDC is enabled on the EKS cluster."
  fi

  info "  OIDC Provider: ${oidc_provider}"

  for svc_entry in "${IRSA_SERVICES[@]}"; do
    local sa_name="${svc_entry%%:*}"
    local sa_namespace="${svc_entry##*:}"
    local role_name="${CLUSTER_NAME}-${sa_name}-role"

    info "  Configuring IRSA for ${sa_name} in namespace ${sa_namespace}..."

    # Check if the IAM role already exists
    if aws iam get-role --role-name "${role_name}" &>/dev/null 2>&1; then
      info "    IAM role '${role_name}' already exists - skipping role creation."
    else
      info "    Creating IAM role '${role_name}'..."

      local trust_policy
      trust_policy=$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::${account_id}:oidc-provider/${oidc_provider}"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "${oidc_provider}:sub": "system:serviceaccount:${sa_namespace}:${sa_name}",
          "${oidc_provider}:aud": "sts.amazonaws.com"
        }
      }
    }
  ]
}
EOF
      )

      aws iam create-role \
        --role-name "${role_name}" \
        --assume-role-policy-document "${trust_policy}" \
        --tags Key=Environment,Value="${ENVIRONMENT}" Key=ManagedBy,Value=bootstrap-script \
        --output text --query 'Role.Arn'
    fi

    # Create or update the Kubernetes ServiceAccount
    local role_arn="arn:aws:iam::${account_id}:role/${role_name}"

    if kubectl get serviceaccount "${sa_name}" -n "${sa_namespace}" &>/dev/null 2>&1; then
      info "    Annotating existing ServiceAccount '${sa_name}'..."
      kubectl annotate serviceaccount "${sa_name}" \
        -n "${sa_namespace}" \
        "eks.amazonaws.com/role-arn=${role_arn}" \
        --overwrite
    else
      info "    Creating ServiceAccount '${sa_name}'..."
      kubectl create serviceaccount "${sa_name}" -n "${sa_namespace}"
      kubectl annotate serviceaccount "${sa_name}" \
        -n "${sa_namespace}" \
        "eks.amazonaws.com/role-arn=${role_arn}"
    fi
  done

  info "IRSA configuration completed."
}

# ==============================================================================
# Step 6: Install KServe
# ==============================================================================
install_kserve() {
  step_banner 6 "Install KServe CRDs and controller (${KSERVE_VERSION})"

  if kubectl get deployment kserve-controller-manager -n kserve &>/dev/null 2>&1; then
    info "KServe is already installed - skipping."
    return 0
  fi

  info "Installing KServe CRDs..."
  kubectl apply -f "https://github.com/kserve/kserve/releases/download/${KSERVE_VERSION}/kserve.yaml" \
    --server-side \
    || die "Failed to install KServe CRDs and controller."

  info "Installing KServe built-in serving runtimes..."
  kubectl apply -f "https://github.com/kserve/kserve/releases/download/${KSERVE_VERSION}/kserve-cluster-resources.yaml" \
    --server-side \
    || warn "Failed to install KServe cluster resources (non-fatal)."

  # Wait for the controller to be ready
  info "Waiting for KServe controller to be ready..."
  kubectl wait --for=condition=Available deployment/kserve-controller-manager \
    -n kserve --timeout=180s

  info "KServe installed successfully."
}

# ==============================================================================
# Step 7: Install Istio service mesh
# ==============================================================================
install_istio() {
  step_banner 7 "Install Istio service mesh (${ISTIO_VERSION})"

  if helm_release_exists "istiod" "istio-system"; then
    info "Istio is already installed - skipping."
    return 0
  fi

  info "Adding Istio Helm repository..."
  helm repo add istio https://istio-release.storage.googleapis.com/charts --force-update
  helm repo update istio

  kubectl create namespace istio-system 2>/dev/null || true

  info "Installing Istio base (CRDs)..."
  helm install istio-base istio/base \
    --namespace istio-system \
    --version "${ISTIO_VERSION}" \
    --wait \
    --timeout 3m

  info "Installing Istiod (control plane)..."
  helm install istiod istio/istiod \
    --namespace istio-system \
    --version "${ISTIO_VERSION}" \
    --set pilot.resources.requests.cpu=200m \
    --set pilot.resources.requests.memory=256Mi \
    --set pilot.autoscaleMin=2 \
    --set meshConfig.accessLogFile=/dev/stdout \
    --set meshConfig.enableTracing=true \
    --set meshConfig.defaultConfig.holdApplicationUntilProxyStarts=true \
    --wait \
    --timeout 5m

  # Enable sidecar injection for inference namespace
  info "Enabling Istio sidecar injection for 'inference' namespace..."
  kubectl label namespace inference istio-injection=enabled --overwrite

  info "Istio service mesh installed successfully."
}

# ==============================================================================
# Step 8: Install Prometheus + Grafana stack
# ==============================================================================
install_monitoring_stack() {
  step_banner 8 "Install Prometheus + Grafana (kube-prometheus-stack ${KUBE_PROMETHEUS_VERSION})"

  if helm_release_exists "kube-prometheus-stack" "monitoring"; then
    info "kube-prometheus-stack is already installed - skipping."
    return 0
  fi

  info "Adding Prometheus community Helm repository..."
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts --force-update
  helm repo update prometheus-community

  info "Installing kube-prometheus-stack..."
  helm install kube-prometheus-stack prometheus-community/kube-prometheus-stack \
    --namespace monitoring \
    --version "${KUBE_PROMETHEUS_VERSION}" \
    --set prometheus.prometheusSpec.retention=30d \
    --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.accessModes[0]=ReadWriteOnce \
    --set prometheus.prometheusSpec.storageSpec.volumeClaimTemplate.spec.resources.requests.storage=100Gi \
    --set prometheus.prometheusSpec.serviceMonitorSelectorNilUsesHelmValues=false \
    --set prometheus.prometheusSpec.podMonitorSelectorNilUsesHelmValues=false \
    --set grafana.enabled=true \
    --set grafana.persistence.enabled=true \
    --set grafana.persistence.size=10Gi \
    --set alertmanager.enabled=true \
    --set alertmanager.alertmanagerSpec.storage.volumeClaimTemplate.spec.accessModes[0]=ReadWriteOnce \
    --set alertmanager.alertmanagerSpec.storage.volumeClaimTemplate.spec.resources.requests.storage=10Gi \
    --set nodeExporter.enabled=true \
    --set kubeStateMetrics.enabled=true \
    --wait \
    --timeout 10m

  info "Monitoring stack installed successfully."
}

# ==============================================================================
# Step 9: Install External Secrets Operator
# ==============================================================================
install_external_secrets() {
  step_banner 9 "Install External Secrets Operator (${EXTERNAL_SECRETS_VERSION})"

  if helm_release_exists "external-secrets" "external-secrets"; then
    info "External Secrets Operator is already installed - skipping."
    return 0
  fi

  info "Adding External Secrets Helm repository..."
  helm repo add external-secrets https://charts.external-secrets.io --force-update
  helm repo update external-secrets

  kubectl create namespace external-secrets 2>/dev/null || true

  info "Installing External Secrets Operator..."
  helm install external-secrets external-secrets/external-secrets \
    --namespace external-secrets \
    --version "${EXTERNAL_SECRETS_VERSION}" \
    --set installCRDs=true \
    --set webhook.port=9443 \
    --set certController.requeueInterval=5m \
    --wait \
    --timeout 5m

  # Create a ClusterSecretStore pointing to AWS Secrets Manager
  info "Creating ClusterSecretStore for AWS Secrets Manager..."
  kubectl apply -f - <<EOF
apiVersion: external-secrets.io/v1beta1
kind: ClusterSecretStore
metadata:
  name: aws-secrets-manager
spec:
  provider:
    aws:
      service: SecretsManager
      region: ${REGION}
      auth:
        jwt:
          serviceAccountRef:
            name: external-secrets
            namespace: external-secrets
EOF

  info "External Secrets Operator installed successfully."
}

# ==============================================================================
# Step 10: Apply NetworkPolicies for namespace isolation
# ==============================================================================
apply_network_policies() {
  step_banner 10 "Apply NetworkPolicies for namespace isolation"

  info "Applying default-deny ingress policies with monitoring exception..."

  for ns in "${NAMESPACES[@]}"; do
    local policy_name="default-deny-ingress"

    if kubectl get networkpolicy "${policy_name}" -n "${ns}" &>/dev/null 2>&1; then
      info "  NetworkPolicy '${policy_name}' already exists in '${ns}' - skipping."
      continue
    fi

    info "  Applying NetworkPolicy in namespace '${ns}'..."
    kubectl apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: ${policy_name}
  namespace: ${ns}
  labels:
    managed-by: bootstrap-script
spec:
  podSelector: {}
  policyTypes:
    - Ingress
  ingress:
    # Allow intra-namespace traffic
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: ${ns}
    # Allow Prometheus scraping from monitoring namespace
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: monitoring
          podSelector:
            matchLabels:
              app.kubernetes.io/name: prometheus
EOF
  done

  # Allow inference namespace to receive traffic from Istio ingress gateway
  info "  Applying Istio ingress allow policy for 'inference' namespace..."
  kubectl apply -f - <<EOF
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-istio-ingress
  namespace: inference
  labels:
    managed-by: bootstrap-script
spec:
  podSelector: {}
  policyTypes:
    - Ingress
  ingress:
    - from:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: istio-system
EOF

  info "NetworkPolicies applied successfully."
}

# ==============================================================================
# Step 11: Create PriorityClasses for GPU workloads
# ==============================================================================
create_priority_classes() {
  step_banner 11 "Create PriorityClasses for GPU workloads"

  # GPU inference - highest priority for serving models
  if kubectl get priorityclass gpu-inference-critical &>/dev/null 2>&1; then
    info "  PriorityClass 'gpu-inference-critical' already exists - skipping."
  else
    info "  Creating PriorityClass 'gpu-inference-critical'..."
    kubectl apply -f - <<EOF
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: gpu-inference-critical
  labels:
    managed-by: bootstrap-script
value: 1000000
globalDefault: false
description: "Critical GPU inference workloads - model serving endpoints"
preemptionPolicy: PreemptLowerPriority
EOF
  fi

  # GPU training - high priority but preemptable by inference
  if kubectl get priorityclass gpu-training-high &>/dev/null 2>&1; then
    info "  PriorityClass 'gpu-training-high' already exists - skipping."
  else
    info "  Creating PriorityClass 'gpu-training-high'..."
    kubectl apply -f - <<EOF
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: gpu-training-high
  labels:
    managed-by: bootstrap-script
value: 750000
globalDefault: false
description: "High-priority GPU training workloads - scheduled training jobs"
preemptionPolicy: PreemptLowerPriority
EOF
  fi

  # GPU batch - lower priority for batch processing
  if kubectl get priorityclass gpu-batch-normal &>/dev/null 2>&1; then
    info "  PriorityClass 'gpu-batch-normal' already exists - skipping."
  else
    info "  Creating PriorityClass 'gpu-batch-normal'..."
    kubectl apply -f - <<EOF
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: gpu-batch-normal
  labels:
    managed-by: bootstrap-script
value: 500000
globalDefault: false
description: "Normal-priority GPU batch workloads - data processing and evaluation"
preemptionPolicy: PreemptLowerPriority
EOF
  fi

  # Platform services - for monitoring, logging, etc.
  if kubectl get priorityclass platform-critical &>/dev/null 2>&1; then
    info "  PriorityClass 'platform-critical' already exists - skipping."
  else
    info "  Creating PriorityClass 'platform-critical'..."
    kubectl apply -f - <<EOF
apiVersion: scheduling.k8s.io/v1
kind: PriorityClass
metadata:
  name: platform-critical
  labels:
    managed-by: bootstrap-script
value: 900000
globalDefault: false
description: "Platform-critical services - monitoring, mesh, secrets"
preemptionPolicy: PreemptLowerPriority
EOF
  fi

  info "PriorityClasses created successfully."
}

# ==============================================================================
# Step 12: Verify all components
# ==============================================================================
verify_components() {
  step_banner 12 "Verify all components are running"

  local failed=()

  info "Checking cert-manager..."
  if kubectl get deployment cert-manager -n cert-manager &>/dev/null 2>&1 && \
     kubectl rollout status deployment/cert-manager -n cert-manager --timeout=30s &>/dev/null 2>&1; then
    info "  [OK] cert-manager"
  else
    warn "  [WARN] cert-manager may not be fully ready"
    failed+=("cert-manager")
  fi

  info "Checking NVIDIA GPU Operator..."
  if kubectl get deployment gpu-operator -n gpu-operator &>/dev/null 2>&1; then
    info "  [OK] NVIDIA GPU Operator"
  else
    warn "  [WARN] NVIDIA GPU Operator may not be fully ready"
    failed+=("gpu-operator")
  fi

  info "Checking KServe..."
  if kubectl get deployment kserve-controller-manager -n kserve &>/dev/null 2>&1; then
    info "  [OK] KServe"
  else
    warn "  [WARN] KServe may not be fully ready"
    failed+=("kserve")
  fi

  info "Checking Istio..."
  if kubectl get deployment istiod -n istio-system &>/dev/null 2>&1 && \
     kubectl rollout status deployment/istiod -n istio-system --timeout=30s &>/dev/null 2>&1; then
    info "  [OK] Istio"
  else
    warn "  [WARN] Istio may not be fully ready"
    failed+=("istio")
  fi

  info "Checking Prometheus stack..."
  if kubectl get statefulset prometheus-kube-prometheus-stack-prometheus -n monitoring &>/dev/null 2>&1; then
    info "  [OK] Prometheus"
  else
    warn "  [WARN] Prometheus may not be fully ready"
    failed+=("prometheus")
  fi

  info "Checking External Secrets Operator..."
  if kubectl get deployment external-secrets -n external-secrets &>/dev/null 2>&1 && \
     kubectl rollout status deployment/external-secrets -n external-secrets --timeout=30s &>/dev/null 2>&1; then
    info "  [OK] External Secrets Operator"
  else
    warn "  [WARN] External Secrets Operator may not be fully ready"
    failed+=("external-secrets")
  fi

  info "Checking namespaces..."
  for ns in "${NAMESPACES[@]}"; do
    if namespace_exists "${ns}"; then
      info "  [OK] Namespace: ${ns}"
    else
      warn "  [WARN] Namespace missing: ${ns}"
      failed+=("namespace:${ns}")
    fi
  done

  echo "" >&2
  if [[ ${#failed[@]} -gt 0 ]]; then
    warn "Some components may need attention: ${failed[*]}"
    warn "Re-run this script or investigate manually."
    return 1
  else
    info "All components verified successfully."
    return 0
  fi
}

# ==============================================================================
# Summary
# ==============================================================================
print_summary() {
  local end_time
  end_time="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

  cat >&2 <<EOF

================================================================================
 BOOTSTRAP SUMMARY
================================================================================
 Cluster:      ${CLUSTER_NAME}
 Region:       ${REGION}
 Environment:  ${ENVIRONMENT}
 Completed:    ${end_time}

 Components installed:
   - cert-manager ${CERT_MANAGER_VERSION}
   - NVIDIA GPU Operator ${GPU_OPERATOR_VERSION}
   - KServe ${KSERVE_VERSION}
   - Istio ${ISTIO_VERSION} (minimal profile)
   - kube-prometheus-stack ${KUBE_PROMETHEUS_VERSION}
   - External Secrets Operator ${EXTERNAL_SECRETS_VERSION}

 Namespaces created:
   $(printf '- %s\n   ' "${NAMESPACES[@]}")

 IRSA configured for:
   $(printf '- %s\n   ' "${IRSA_SERVICES[@]}")

 PriorityClasses:
   - gpu-inference-critical (1000000)
   - gpu-training-high (750000)
   - gpu-batch-normal (500000)
   - platform-critical (900000)

 NetworkPolicies:
   - Default deny ingress per namespace
   - Prometheus scraping allowed cross-namespace
   - Istio ingress allowed to inference namespace

 Next steps:
   1. Configure IAM policies for IRSA roles (S3, SageMaker, etc.)
   2. Deploy MLflow tracking server to 'mlops' namespace
   3. Deploy model inference services to 'inference' namespace
   4. Configure Grafana dashboards and alerting rules
   5. Set up ExternalSecret resources for application secrets
================================================================================
EOF
}

# ==============================================================================
# Main execution
# ==============================================================================
main() {
  local start_time
  start_time="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

  info "Starting MLOps EKS cluster bootstrap at ${start_time}"
  info "Script: ${SCRIPT_DIR}/${SCRIPT_NAME}"

  parse_args "$@"

  info "Configuration:"
  info "  Cluster:     ${CLUSTER_NAME}"
  info "  Region:      ${REGION}"
  info "  Environment: ${ENVIRONMENT}"

  check_prerequisites

  verify_cluster_access
  create_namespaces
  install_cert_manager
  install_gpu_operator
  setup_irsa
  install_kserve
  install_istio
  install_monitoring_stack
  install_external_secrets
  apply_network_policies
  create_priority_classes
  verify_components

  print_summary

  info "Bootstrap completed successfully."
}

main "$@"
