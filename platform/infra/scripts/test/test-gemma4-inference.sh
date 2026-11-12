#!/usr/bin/env bash
set -euo pipefail
# test-gemma4-inference.sh - post-deploy smoke tests for the Gemma4 InferenceService
#
# [PENDING OPUS REVIEW] - Script only, not yet run. RFPB-196 Phase 2 explicitly
# defers applying gemma4_inference_service/vllm_gpu_gemma4_runtime to the dev
# cluster; this script has no target to test against yet. Do not run until
# `make apply ENV=dev` (services project, enable_crs=true) has deployed the
# InferenceService AND its predictor pod reports Ready.
#
# Ticket:     RFPB-196 - Gemma4 inference on KServe (dev)
# InferenceService: gemma4-26b
# Namespace:  dev-ai-inference
# Runs from *inside* the cluster (a throwaway test pod in the same namespace),
# not through the ingress/gateway -- per RFPB-196 instructions.
#
# Usage:
#   ./test-gemma4-inference.sh [options]
# Options:
#   --namespace <ns>     Kubernetes namespace (default: dev-ai-inference)
#   --isvc <name>         InferenceService name (default: gemma4-26b)
#   --kube-context <ctx>  kubectl context (default: current context)
#   --skip-gpu             Skip nvidia-smi check (e.g. no exec access)
#   --skip-streaming        Skip the streaming completion test
#   -h|--help               Show this help

readonly SCRIPT_NAME="$(basename "$0")"
NAMESPACE="dev-ai-inference"
ISVC_NAME="gemma4-26b"
KUBE_CONTEXT=""
SKIP_GPU="false"
SKIP_STREAMING="false"
readonly TEST_POD="gemma4-test-client-$(date -u +%H%M%S)"

readonly RED='\033[0;31m'
readonly YELLOW='\033[0;33m'
readonly GREEN='\033[0;32m'
readonly BLUE='\033[0;34m'
readonly NC='\033[0m'
log_info()    { echo -e "${BLUE}[INFO]${NC}  $(date -u +%H:%M:%S) ${SCRIPT_NAME}: $*" >&2; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $(date -u +%H:%M:%S) ${SCRIPT_NAME}: $*" >&2; }
log_error()   { echo -e "${RED}[ERR]${NC}   $(date -u +%H:%M:%S) ${SCRIPT_NAME}: $*" >&2; }
log_success() { echo -e "${GREEN}[OK]${NC}    $(date -u +%H:%M:%S) ${SCRIPT_NAME}: $*" >&2; }

usage() {
  sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --namespace) NAMESPACE="$2"; shift 2 ;;
    --isvc) ISVC_NAME="$2"; shift 2 ;;
    --kube-context) KUBE_CONTEXT="$2"; shift 2 ;;
    --skip-gpu) SKIP_GPU="true"; shift ;;
    --skip-streaming) SKIP_STREAMING="true"; shift ;;
    -h|--help) usage ;;
    *) log_error "Unknown option: $1"; usage ;;
  esac
done

kctl() {
  if [[ -n "${KUBE_CONTEXT}" ]]; then
    kubectl --context "${KUBE_CONTEXT}" -n "${NAMESPACE}" "$@"
  else
    kubectl -n "${NAMESPACE}" "$@"
  fi
}

cleanup() {
  kctl delete pod "${TEST_POD}" --ignore-not-found --wait=false >/dev/null 2>&1 || true
}
trap cleanup EXIT

FAILURES=0
fail() { log_error "$1"; FAILURES=$((FAILURES + 1)); }

# ---- 0. preconditions ----
log_info "Checking InferenceService '${ISVC_NAME}' in namespace '${NAMESPACE}'"
if ! kctl get inferenceservice "${ISVC_NAME}" >/dev/null 2>&1; then
  log_error "InferenceService '${ISVC_NAME}' not found in '${NAMESPACE}'. Deploy it first (make apply ENV=dev, enable_crs=true)."
  exit 1
fi

READY="$(kctl get inferenceservice "${ISVC_NAME}" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || echo "")"
if [[ "${READY}" != "True" ]]; then
  log_error "InferenceService '${ISVC_NAME}' is not Ready (status='${READY:-unknown}'). Check: kubectl -n ${NAMESPACE} describe inferenceservice ${ISVC_NAME}"
  exit 1
fi
log_success "InferenceService '${ISVC_NAME}' is Ready"

# RawDeployment mode (kserve.tf: kserve.controller.deploymentMode=RawDeployment) names the
# predictor Service "<isvc>-predictor"; fall back to the bare isvc name for older/other modes.
SVC_HOST=""
for candidate in "${ISVC_NAME}-predictor" "${ISVC_NAME}"; do
  if kctl get svc "${candidate}" >/dev/null 2>&1; then
    SVC_HOST="${candidate}.${NAMESPACE}.svc.cluster.local"
    break
  fi
done
if [[ -z "${SVC_HOST}" ]]; then
  log_error "Could not find a predictor Service for '${ISVC_NAME}' (tried ${ISVC_NAME}-predictor, ${ISVC_NAME}). Run: kubectl -n ${NAMESPACE} get svc"
  exit 1
fi
log_info "Predictor service: ${SVC_HOST}:8000"

PRED_POD="$(kctl get pods -l "serving.kserve.io/inferenceservice=${ISVC_NAME}" -o jsonpath='{.items[0].metadata.name}' 2>/dev/null || echo "")"
if [[ -z "${PRED_POD}" ]]; then
  fail "No predictor pod found for InferenceService '${ISVC_NAME}'"
else
  log_info "Predictor pod: ${PRED_POD}"
fi

# ---- test client pod (curl + jq) ----
log_info "Launching throwaway test client pod '${TEST_POD}'"
kctl run "${TEST_POD}" --image=curlimages/curl:8.10.1 --restart=Never --command -- sleep 600 >/dev/null
kctl wait --for=condition=Ready "pod/${TEST_POD}" --timeout=60s >/dev/null

run_in_test_pod() { kctl exec "${TEST_POD}" -- "$@"; }

# ---- 1. health check ----
log_info "1/5 Health check: GET http://${SVC_HOST}:8000/health"
if run_in_test_pod curl -sf -o /dev/null -w '%{http_code}' "http://${SVC_HOST}:8000/health" | grep -q '^200$'; then
  log_success "Health check passed"
else
  fail "Health check failed (non-200 or unreachable)"
fi

# ---- 2. chat completion ----
log_info "2/5 Chat completion: POST http://${SVC_HOST}:8000/v1/chat/completions"
CHAT_PAYLOAD='{"model":"gemma4-26b","messages":[{"role":"user","content":"Say OK in one word."}],"max_tokens":16}'
CHAT_RESPONSE="$(run_in_test_pod curl -sf -X POST "http://${SVC_HOST}:8000/v1/chat/completions" \
  -H 'Content-Type: application/json' -d "${CHAT_PAYLOAD}" || echo "")"
if echo "${CHAT_RESPONSE}" | grep -q '"choices"'; then
  log_success "Chat completion returned a choices[] payload"
else
  fail "Chat completion failed or missing 'choices' in response: ${CHAT_RESPONSE:0:300}"
fi

# ---- 3. text completion ----
log_info "3/5 Text completion: POST http://${SVC_HOST}:8000/v1/completions"
COMPLETIONS_PAYLOAD='{"model":"gemma4-26b","prompt":"The capital of India is","max_tokens":8}'
COMPLETIONS_RESPONSE="$(run_in_test_pod curl -sf -X POST "http://${SVC_HOST}:8000/v1/completions" \
  -H 'Content-Type: application/json' -d "${COMPLETIONS_PAYLOAD}" || echo "")"
if echo "${COMPLETIONS_RESPONSE}" | grep -q '"choices"'; then
  log_success "Text completion returned a choices[] payload"
else
  fail "Text completion failed or missing 'choices' in response: ${COMPLETIONS_RESPONSE:0:300}"
fi

# ---- 4. streaming ----
if [[ "${SKIP_STREAMING}" == "true" ]]; then
  log_warn "4/5 Streaming test skipped (--skip-streaming)"
else
  log_info "4/5 Streaming completion: POST .../v1/chat/completions with stream=true"
  STREAM_PAYLOAD='{"model":"gemma4-26b","messages":[{"role":"user","content":"Count to 3."}],"max_tokens":32,"stream":true}'
  STREAM_CHUNKS="$(run_in_test_pod curl -sf -N -X POST "http://${SVC_HOST}:8000/v1/chat/completions" \
    -H 'Content-Type: application/json' -d "${STREAM_PAYLOAD}" | grep -c '^data: ' || echo "0")"
  if [[ "${STREAM_CHUNKS}" -gt 1 ]]; then
    log_success "Streaming returned ${STREAM_CHUNKS} SSE 'data:' chunks"
  else
    fail "Streaming test did not return multiple SSE chunks (got ${STREAM_CHUNKS})"
  fi
fi

# ---- 5. GPU utilization + logs ----
if [[ "${SKIP_GPU}" == "true" ]]; then
  log_warn "5/5 GPU utilization check skipped (--skip-gpu)"
elif [[ -n "${PRED_POD}" ]]; then
  log_info "5/5 GPU utilization: kubectl exec ${PRED_POD} -- nvidia-smi"
  if kctl exec "${PRED_POD}" -c kserve-container -- nvidia-smi --query-gpu=name,memory.used,memory.total,utilization.gpu --format=csv,noheader 2>/dev/null; then
    log_success "nvidia-smi reachable in predictor container"
  else
    fail "Could not run nvidia-smi in predictor container '${PRED_POD}'"
  fi
else
  fail "5/5 GPU utilization check skipped: no predictor pod found"
fi

if [[ -n "${PRED_POD}" ]]; then
  log_info "vLLM startup log tail (last 30 lines, ${PRED_POD}):"
  kctl logs "${PRED_POD}" -c kserve-container --tail=30 || log_warn "Could not fetch logs for ${PRED_POD}"
fi

echo
if [[ "${FAILURES}" -eq 0 ]]; then
  log_success "All checks passed for InferenceService '${ISVC_NAME}'"
  exit 0
else
  log_error "${FAILURES} check(s) failed for InferenceService '${ISVC_NAME}'"
  exit 1
fi
