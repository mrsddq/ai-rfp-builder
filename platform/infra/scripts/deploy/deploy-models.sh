#!/usr/bin/env bash
set -euo pipefail

# =============================================================================
# deploy-models.sh - Deploy ML models to KServe on Kubernetes
# =============================================================================
# Deploys Qwen3-32B, Mistral Small 3, and BGE-M3 models with canary rollout,
# autoscaling, health probes, and automatic rollback on failure.
# =============================================================================

readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
readonly TIMESTAMP="$(date +%Y%m%d-%H%M%S)"

# Defaults
MODEL=""
ENVIRONMENT="production"
DRY_RUN=false
NAMESPACE=""
S3_BUCKET=""
ROLLOUT_TIMEOUT=600
SMOKE_TEST_TIMEOUT=60
CANARY_TRAFFIC_PERCENT=10

# =============================================================================
# Logging
# =============================================================================

log_timestamp() {
    date '+%Y-%m-%d %H:%M:%S'
}

info() {
    echo "[$(log_timestamp)] [INFO]  $*" >&2
}

warn() {
    echo "[$(log_timestamp)] [WARN]  $*" >&2
}

error() {
    echo "[$(log_timestamp)] [ERROR] $*" >&2
}

fatal() {
    error "$@"
    exit 1
}

# =============================================================================
# Usage
# =============================================================================

usage() {
    cat <<EOF
Usage: ${SCRIPT_NAME} --model <model> --environment <env> [OPTIONS]

Deploy ML models to KServe on Kubernetes.

Required:
  --model <name>          Model to deploy: qwen3-32b, mistral-small-3, bge-m3, or all
  --environment <env>     Target environment: staging, production

Options:
  --dry-run               Generate and display YAML without applying
  --namespace <ns>        Kubernetes namespace (default: ml-serving-<environment>)
  --s3-bucket <bucket>    S3 bucket for model artifacts (default: meity-models-<environment>)
  --rollout-timeout <s>   Timeout in seconds for rollout (default: 600)
  --canary-percent <n>    Canary traffic percentage (default: 10)
  -h, --help              Show this help message

Examples:
  ${SCRIPT_NAME} --model qwen3-32b --environment production
  ${SCRIPT_NAME} --model all --environment staging --dry-run
  ${SCRIPT_NAME} --model bge-m3 --environment production --canary-percent 20
EOF
    exit 0
}

# =============================================================================
# Argument Parsing
# =============================================================================

parse_args() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
            --model)
                MODEL="$2"
                shift 2
                ;;
            --environment)
                ENVIRONMENT="$2"
                shift 2
                ;;
            --dry-run)
                DRY_RUN=true
                shift
                ;;
            --namespace)
                NAMESPACE="$2"
                shift 2
                ;;
            --s3-bucket)
                S3_BUCKET="$2"
                shift 2
                ;;
            --rollout-timeout)
                ROLLOUT_TIMEOUT="$2"
                shift 2
                ;;
            --canary-percent)
                CANARY_TRAFFIC_PERCENT="$2"
                shift 2
                ;;
            -h|--help)
                usage
                ;;
            *)
                fatal "Unknown option: $1. Use --help for usage."
                ;;
        esac
    done

    # Validate required args
    if [[ -z "${MODEL}" ]]; then
        fatal "Missing required argument: --model"
    fi

    if [[ "${MODEL}" != "qwen3-32b" && "${MODEL}" != "mistral-small-3" && "${MODEL}" != "bge-m3" && "${MODEL}" != "all" ]]; then
        fatal "Invalid model: ${MODEL}. Must be one of: qwen3-32b, mistral-small-3, bge-m3, all"
    fi

    if [[ "${ENVIRONMENT}" != "staging" && "${ENVIRONMENT}" != "production" ]]; then
        fatal "Invalid environment: ${ENVIRONMENT}. Must be one of: staging, production"
    fi

    # Set defaults based on environment
    if [[ -z "${NAMESPACE}" ]]; then
        NAMESPACE="ml-serving-${ENVIRONMENT}"
    fi

    if [[ -z "${S3_BUCKET}" ]]; then
        S3_BUCKET="meity-models-${ENVIRONMENT}"
    fi
}

# =============================================================================
# Prerequisites Check
# =============================================================================

check_prerequisites() {
    info "Checking prerequisites..."

    local missing=()

    if ! command -v kubectl &>/dev/null; then
        missing+=("kubectl")
    fi

    if ! command -v curl &>/dev/null; then
        missing+=("curl")
    fi

    if [[ ${#missing[@]} -gt 0 ]]; then
        fatal "Missing required tools: ${missing[*]}"
    fi

    # Verify cluster connectivity
    if ! kubectl cluster-info &>/dev/null; then
        fatal "Cannot connect to Kubernetes cluster. Check your kubeconfig."
    fi

    # Verify namespace exists
    if ! kubectl get namespace "${NAMESPACE}" &>/dev/null; then
        fatal "Namespace '${NAMESPACE}' does not exist."
    fi

    # Verify KServe CRDs are installed
    if ! kubectl get crd inferenceservices.serving.kserve.io &>/dev/null; then
        fatal "KServe CRDs not found. Is KServe installed on this cluster?"
    fi

    info "Prerequisites check passed."
}

# =============================================================================
# Model Deployment Functions
# =============================================================================

generate_qwen3_32b_yaml() {
    local stable_traffic=$((100 - CANARY_TRAFFIC_PERCENT))

    cat <<EOF
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata:
  name: qwen3-32b
  namespace: ${NAMESPACE}
  labels:
    app.kubernetes.io/name: qwen3-32b
    app.kubernetes.io/component: llm
    app.kubernetes.io/managed-by: deploy-models
    environment: ${ENVIRONMENT}
  annotations:
    serving.kserve.io/autoscalerClass: hpa
    serving.kserve.io/targetUtilizationPercentage: "70"
    serving.kserve.io/metrics: "cpu"
spec:
  predictor:
    minReplicas: 1
    maxReplicas: 4
    containerConcurrency: 8
    timeout: 300
    canaryTrafficPercent: ${CANARY_TRAFFIC_PERCENT}
    tolerations:
      - key: "nvidia.com/gpu"
        operator: "Exists"
        effect: "NoSchedule"
      - key: "gpu-node-pool"
        operator: "Equal"
        value: "a100"
        effect: "NoSchedule"
    nodeSelector:
      cloud.google.com/gke-accelerator: nvidia-tesla-a100
    containers:
      - name: kserve-container
        image: vllm/vllm-openai:v0.6.4
        args:
          - "--model"
          - "/mnt/models/qwen3-32b"
          - "--tensor-parallel-size"
          - "4"
          - "--max-model-len"
          - "32768"
          - "--gpu-memory-utilization"
          - "0.92"
          - "--dtype"
          - "bfloat16"
          - "--trust-remote-code"
          - "--enable-chunked-prefill"
          - "--max-num-batched-tokens"
          - "65536"
          - "--served-model-name"
          - "qwen3-32b"
        env:
          - name: MODEL_ID
            value: "Qwen/Qwen3-32B"
          - name: S3_MODEL_PATH
            value: "s3://${S3_BUCKET}/models/qwen3-32b/latest"
          - name: QUANTIZATION
            value: "none"
          - name: HF_HUB_OFFLINE
            value: "1"
          - name: VLLM_ATTENTION_BACKEND
            value: "FLASH_ATTN"
        resources:
          requests:
            cpu: "16"
            memory: "128Gi"
            nvidia.com/gpu: "4"
          limits:
            cpu: "32"
            memory: "256Gi"
            nvidia.com/gpu: "4"
        ports:
          - containerPort: 8000
            protocol: TCP
        readinessProbe:
          httpGet:
            path: /health
            port: 8000
          initialDelaySeconds: 120
          periodSeconds: 10
          timeoutSeconds: 5
          failureThreshold: 6
        livenessProbe:
          httpGet:
            path: /health
            port: 8000
          initialDelaySeconds: 180
          periodSeconds: 30
          timeoutSeconds: 10
          failureThreshold: 3
        startupProbe:
          httpGet:
            path: /health
            port: 8000
          initialDelaySeconds: 60
          periodSeconds: 15
          timeoutSeconds: 10
          failureThreshold: 40
    storageUri: "s3://${S3_BUCKET}/models/qwen3-32b/latest"
EOF
}

generate_mistral_small_3_yaml() {
    local stable_traffic=$((100 - CANARY_TRAFFIC_PERCENT))

    cat <<EOF
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata:
  name: mistral-small-3
  namespace: ${NAMESPACE}
  labels:
    app.kubernetes.io/name: mistral-small-3
    app.kubernetes.io/component: llm
    app.kubernetes.io/managed-by: deploy-models
    environment: ${ENVIRONMENT}
  annotations:
    serving.kserve.io/autoscalerClass: hpa
    serving.kserve.io/targetUtilizationPercentage: "75"
    serving.kserve.io/metrics: "cpu"
spec:
  predictor:
    minReplicas: 1
    maxReplicas: 6
    containerConcurrency: 12
    timeout: 180
    canaryTrafficPercent: ${CANARY_TRAFFIC_PERCENT}
    tolerations:
      - key: "nvidia.com/gpu"
        operator: "Exists"
        effect: "NoSchedule"
      - key: "gpu-node-pool"
        operator: "Equal"
        value: "a100"
        effect: "NoSchedule"
    nodeSelector:
      cloud.google.com/gke-accelerator: nvidia-tesla-a100
    containers:
      - name: kserve-container
        image: vllm/vllm-openai:v0.6.4
        args:
          - "--model"
          - "/mnt/models/mistral-small-3"
          - "--tensor-parallel-size"
          - "2"
          - "--max-model-len"
          - "16384"
          - "--gpu-memory-utilization"
          - "0.90"
          - "--dtype"
          - "bfloat16"
          - "--trust-remote-code"
          - "--enable-chunked-prefill"
          - "--max-num-batched-tokens"
          - "32768"
          - "--served-model-name"
          - "mistral-small-3"
        env:
          - name: MODEL_ID
            value: "mistralai/Mistral-Small-3.1-24B-Instruct-2503"
          - name: S3_MODEL_PATH
            value: "s3://${S3_BUCKET}/models/mistral-small-3/latest"
          - name: QUANTIZATION
            value: "none"
          - name: HF_HUB_OFFLINE
            value: "1"
          - name: VLLM_ATTENTION_BACKEND
            value: "FLASH_ATTN"
        resources:
          requests:
            cpu: "8"
            memory: "64Gi"
            nvidia.com/gpu: "2"
          limits:
            cpu: "16"
            memory: "128Gi"
            nvidia.com/gpu: "2"
        ports:
          - containerPort: 8000
            protocol: TCP
        readinessProbe:
          httpGet:
            path: /health
            port: 8000
          initialDelaySeconds: 90
          periodSeconds: 10
          timeoutSeconds: 5
          failureThreshold: 6
        livenessProbe:
          httpGet:
            path: /health
            port: 8000
          initialDelaySeconds: 120
          periodSeconds: 30
          timeoutSeconds: 10
          failureThreshold: 3
        startupProbe:
          httpGet:
            path: /health
            port: 8000
          initialDelaySeconds: 45
          periodSeconds: 10
          timeoutSeconds: 10
          failureThreshold: 30
    storageUri: "s3://${S3_BUCKET}/models/mistral-small-3/latest"
EOF
}

generate_bge_m3_yaml() {
    local stable_traffic=$((100 - CANARY_TRAFFIC_PERCENT))

    cat <<EOF
apiVersion: serving.kserve.io/v1beta1
kind: InferenceService
metadata:
  name: bge-m3
  namespace: ${NAMESPACE}
  labels:
    app.kubernetes.io/name: bge-m3
    app.kubernetes.io/component: embedding
    app.kubernetes.io/managed-by: deploy-models
    environment: ${ENVIRONMENT}
  annotations:
    serving.kserve.io/autoscalerClass: hpa
    serving.kserve.io/targetUtilizationPercentage: "80"
    serving.kserve.io/metrics: "cpu"
spec:
  predictor:
    minReplicas: 2
    maxReplicas: 10
    containerConcurrency: 32
    timeout: 60
    canaryTrafficPercent: ${CANARY_TRAFFIC_PERCENT}
    tolerations:
      - key: "nvidia.com/gpu"
        operator: "Exists"
        effect: "NoSchedule"
      - key: "gpu-node-pool"
        operator: "Equal"
        value: "a10g"
        effect: "NoSchedule"
    nodeSelector:
      cloud.google.com/gke-accelerator: nvidia-l4
    containers:
      - name: kserve-container
        image: ghcr.io/meity-rfp/embedding-server:1.4.0
        args:
          - "--model-path"
          - "/mnt/models/bge-m3"
          - "--max-batch-size"
          - "64"
          - "--max-sequence-length"
          - "8192"
        env:
          - name: MODEL_ID
            value: "BAAI/bge-m3"
          - name: S3_MODEL_PATH
            value: "s3://${S3_BUCKET}/models/bge-m3/latest"
          - name: QUANTIZATION
            value: "fp16"
          - name: HF_HUB_OFFLINE
            value: "1"
          - name: EMBEDDING_DIMENSION
            value: "1024"
          - name: NORMALIZE_EMBEDDINGS
            value: "true"
        resources:
          requests:
            cpu: "4"
            memory: "16Gi"
            nvidia.com/gpu: "1"
          limits:
            cpu: "8"
            memory: "32Gi"
            nvidia.com/gpu: "1"
        ports:
          - containerPort: 8080
            protocol: TCP
        readinessProbe:
          httpGet:
            path: /health
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 5
          timeoutSeconds: 3
          failureThreshold: 5
        livenessProbe:
          httpGet:
            path: /health
            port: 8080
          initialDelaySeconds: 45
          periodSeconds: 15
          timeoutSeconds: 5
          failureThreshold: 3
        startupProbe:
          httpGet:
            path: /health
            port: 8080
          initialDelaySeconds: 15
          periodSeconds: 5
          timeoutSeconds: 5
          failureThreshold: 24
    storageUri: "s3://${S3_BUCKET}/models/bge-m3/latest"
EOF
}

# =============================================================================
# Deployment Logic
# =============================================================================

get_current_revision() {
    local model_name="$1"
    kubectl get inferenceservice "${model_name}" \
        -n "${NAMESPACE}" \
        -o jsonpath='{.metadata.resourceVersion}' 2>/dev/null || echo ""
}

save_rollback_state() {
    local model_name="$1"
    local rollback_dir="/tmp/kserve-rollback-${TIMESTAMP}"
    mkdir -p "${rollback_dir}"

    if kubectl get inferenceservice "${model_name}" -n "${NAMESPACE}" &>/dev/null; then
        kubectl get inferenceservice "${model_name}" \
            -n "${NAMESPACE}" \
            -o yaml > "${rollback_dir}/${model_name}.yaml"
        info "Saved rollback state to ${rollback_dir}/${model_name}.yaml"
    else
        info "No existing deployment found for ${model_name} - no rollback state to save."
    fi
}

rollback() {
    local model_name="$1"
    local rollback_dir="/tmp/kserve-rollback-${TIMESTAMP}"
    local rollback_file="${rollback_dir}/${model_name}.yaml"

    error "Initiating rollback for ${model_name}..."

    if [[ -f "${rollback_file}" ]]; then
        info "Restoring previous InferenceService state..."
        if kubectl apply -f "${rollback_file}" -n "${NAMESPACE}"; then
            info "Rollback applied successfully for ${model_name}."
            info "Waiting for rollback to stabilize..."
            wait_for_ready "${model_name}" 300 || warn "Rollback may not have fully stabilized."
        else
            error "Rollback apply failed for ${model_name}! Manual intervention required."
            error "Rollback file preserved at: ${rollback_file}"
        fi
    else
        warn "No rollback state available for ${model_name}. Attempting to delete canary..."
        # If no prior state, set canary traffic to 0 to revert
        kubectl patch inferenceservice "${model_name}" \
            -n "${NAMESPACE}" \
            --type='json' \
            -p='[{"op": "replace", "path": "/spec/predictor/canaryTrafficPercent", "value": 0}]' \
            2>/dev/null || warn "Could not patch canary traffic."
    fi
}

wait_for_ready() {
    local model_name="$1"
    local timeout="${2:-${ROLLOUT_TIMEOUT}}"
    local interval=10
    local elapsed=0

    info "Waiting for InferenceService '${model_name}' to become Ready (timeout: ${timeout}s)..."

    while [[ ${elapsed} -lt ${timeout} ]]; do
        local ready
        ready=$(kubectl get inferenceservice "${model_name}" \
            -n "${NAMESPACE}" \
            -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "")

        if [[ "${ready}" == "True" ]]; then
            info "InferenceService '${model_name}' is Ready after ${elapsed}s."
            return 0
        fi

        local reason
        reason=$(kubectl get inferenceservice "${model_name}" \
            -n "${NAMESPACE}" \
            -o jsonpath='{.status.conditions[?(@.type=="Ready")].message}' 2>/dev/null || echo "")

        if [[ -n "${reason}" ]]; then
            info "Status: ${reason} (${elapsed}s/${timeout}s)"
        fi

        sleep "${interval}"
        elapsed=$((elapsed + interval))
    done

    error "Timed out waiting for '${model_name}' to become Ready after ${timeout}s."
    return 1
}

run_smoke_test() {
    local model_name="$1"
    local model_type="$2"

    info "Running smoke test for ${model_name}..."

    # Get the inference service URL
    local service_url
    service_url=$(kubectl get inferenceservice "${model_name}" \
        -n "${NAMESPACE}" \
        -o jsonpath='{.status.url}' 2>/dev/null || echo "")

    if [[ -z "${service_url}" ]]; then
        error "Could not determine service URL for ${model_name}."
        return 1
    fi

    info "Service URL: ${service_url}"

    local test_payload
    local expected_field
    local endpoint

    case "${model_type}" in
        llm)
            endpoint="${service_url}/v1/completions"
            test_payload='{
                "model": "'"${model_name}"'",
                "prompt": "Hello, this is a health check. Reply with OK.",
                "max_tokens": 10,
                "temperature": 0
            }'
            expected_field=".choices"
            ;;
        embedding)
            endpoint="${service_url}/v1/embeddings"
            test_payload='{
                "input": "smoke test embedding generation",
                "model": "'"${model_name}"'"
            }'
            expected_field=".data"
            ;;
        *)
            error "Unknown model type: ${model_type}"
            return 1
            ;;
    esac

    info "Sending test request to ${endpoint}..."

    local http_code
    http_code=$(curl -s -o /tmp/smoke-test-response-${model_name}.json \
        -w "%{http_code}" \
        --max-time "${SMOKE_TEST_TIMEOUT}" \
        -H "Content-Type: application/json" \
        -d "${test_payload}" \
        "${endpoint}" 2>/dev/null || echo "000")

    if [[ "${http_code}" -ge 200 && "${http_code}" -lt 300 ]]; then
        local response
        response=$(cat /tmp/smoke-test-response-${model_name}.json)
        # Verify expected field exists in response
        if echo "${response}" | python3 -c "
import sys, json
data = json.load(sys.stdin)
field = '$(echo ${expected_field} | tr -d '.')'
assert field in data, f'Missing expected field: {field}'
" 2>/dev/null; then
            info "Smoke test PASSED for ${model_name} (HTTP ${http_code})."
            rm -f /tmp/smoke-test-response-${model_name}.json
            return 0
        else
            error "Smoke test response missing expected field '${expected_field}'."
            error "Response: $(cat /tmp/smoke-test-response-${model_name}.json)"
            rm -f /tmp/smoke-test-response-${model_name}.json
            return 1
        fi
    else
        error "Smoke test FAILED for ${model_name} (HTTP ${http_code})."
        if [[ -f /tmp/smoke-test-response-${model_name}.json ]]; then
            error "Response: $(cat /tmp/smoke-test-response-${model_name}.json)"
            rm -f /tmp/smoke-test-response-${model_name}.json
        fi
        return 1
    fi
}

deploy_model() {
    local model_name="$1"
    local model_type="$2"
    local generate_func="$3"

    info "=========================================="
    info "Deploying model: ${model_name}"
    info "Environment: ${ENVIRONMENT}"
    info "Namespace: ${NAMESPACE}"
    info "Canary traffic: ${CANARY_TRAFFIC_PERCENT}%"
    info "=========================================="

    # Generate the YAML
    local yaml_content
    yaml_content=$("${generate_func}")

    if [[ "${DRY_RUN}" == "true" ]]; then
        info "[DRY RUN] Generated YAML for ${model_name}:"
        echo "---"
        echo "${yaml_content}"
        echo "---"
        info "[DRY RUN] Skipping apply, wait, and smoke test."
        return 0
    fi

    # Save current state for rollback
    save_rollback_state "${model_name}"

    # Apply the InferenceService
    info "Applying InferenceService for ${model_name}..."
    if ! echo "${yaml_content}" | kubectl apply -f - ; then
        error "Failed to apply InferenceService for ${model_name}."
        rollback "${model_name}"
        return 1
    fi

    info "InferenceService applied. Waiting for Ready state..."

    # Wait for the service to be ready
    if ! wait_for_ready "${model_name}"; then
        error "Deployment did not become ready in time."
        rollback "${model_name}"
        return 1
    fi

    # Run smoke test
    if ! run_smoke_test "${model_name}" "${model_type}"; then
        error "Smoke test failed. Initiating rollback..."
        rollback "${model_name}"
        return 1
    fi

    info "Model ${model_name} deployed successfully with ${CANARY_TRAFFIC_PERCENT}% canary traffic."
    info "To promote canary to full traffic, run:"
    info "  kubectl patch inferenceservice ${model_name} -n ${NAMESPACE} --type='json' -p='[{\"op\": \"remove\", \"path\": \"/spec/predictor/canaryTrafficPercent\"}]'"

    return 0
}

# =============================================================================
# Main
# =============================================================================

main() {
    parse_args "$@"

    info "Starting model deployment"
    info "Model: ${MODEL}"
    info "Environment: ${ENVIRONMENT}"
    info "Namespace: ${NAMESPACE}"
    info "Dry run: ${DRY_RUN}"

    if [[ "${DRY_RUN}" == "false" ]]; then
        check_prerequisites
    fi

    local deploy_failed=false
    local models_deployed=0
    local models_failed=0

    deploy_single_model() {
        local name="$1"
        local type="$2"
        local generator="$3"

        if deploy_model "${name}" "${type}" "${generator}"; then
            models_deployed=$((models_deployed + 1))
        else
            models_failed=$((models_failed + 1))
            deploy_failed=true
        fi
    }

    case "${MODEL}" in
        qwen3-32b)
            deploy_single_model "qwen3-32b" "llm" "generate_qwen3_32b_yaml"
            ;;
        mistral-small-3)
            deploy_single_model "mistral-small-3" "llm" "generate_mistral_small_3_yaml"
            ;;
        bge-m3)
            deploy_single_model "bge-m3" "embedding" "generate_bge_m3_yaml"
            ;;
        all)
            info "Deploying all models sequentially..."
            deploy_single_model "qwen3-32b" "llm" "generate_qwen3_32b_yaml"
            deploy_single_model "mistral-small-3" "llm" "generate_mistral_small_3_yaml"
            deploy_single_model "bge-m3" "embedding" "generate_bge_m3_yaml"
            ;;
    esac

    info "=========================================="
    info "Deployment Summary"
    info "=========================================="
    info "Models deployed successfully: ${models_deployed}"
    info "Models failed: ${models_failed}"

    if [[ "${deploy_failed}" == "true" ]]; then
        fatal "One or more model deployments failed. Check logs above for details."
    fi

    info "All deployments completed successfully."
}

main "$@"
