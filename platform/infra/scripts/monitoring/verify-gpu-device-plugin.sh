#!/usr/bin/env bash
set -euo pipefail

# [PENDING OPUS REVIEW]
# verify-gpu-device-plugin.sh - RFPB-196 read-only GPU readiness verification
#
# Checks, for the dev cluster (mum-k8s-rfp-builder-dev), that the Karpenter GPU
# node pool, the nvidia-device-plugin DaemonSet, and the kubelet's advertised
# nvidia.com/gpu allocatable are all actually in place -- the three things
# that must be true before a vLLM ServingRuntime pod (RFPB-196) can schedule.
# Read-only: every check is `kubectl get`/`describe`, no mutations.
#
# Usage: ./verify-gpu-device-plugin.sh

readonly SCRIPT_NAME="$(basename "$0")"
readonly DEVICE_PLUGIN_NAMESPACE="kube-system"
readonly DEVICE_PLUGIN_RELEASE="nvidia-device-plugin"
readonly GPU_LABEL="nvidia.com/gpu=present"

readonly RED='\033[0;31m'
readonly YELLOW='\033[0;33m'
readonly GREEN='\033[0;32m'
readonly NC='\033[0m'

FAILED=0

log_pass() { echo -e "${GREEN}[PASS]${NC} ${SCRIPT_NAME}: $*"; }
log_warn() { echo -e "${YELLOW}[WARN]${NC} ${SCRIPT_NAME}: $*"; }
log_fail() {
  echo -e "${RED}[FAIL]${NC} ${SCRIPT_NAME}: $*"
  FAILED=1
}

# --- Check 1: Karpenter GPU NodePool/EC2NodeClass exist and a GPU node is Ready ---

check_gpu_nodepool() {
  if ! kubectl get nodepool gpu-dev &>/dev/null; then
    log_fail "Karpenter NodePool 'gpu-dev' not found"
    return
  fi
  log_pass "Karpenter NodePool 'gpu-dev' exists"

  if ! kubectl get ec2nodeclass gpu-fallback &>/dev/null; then
    log_fail "Karpenter EC2NodeClass 'gpu-fallback' not found"
    return
  fi
  log_pass "Karpenter EC2NodeClass 'gpu-fallback' exists"

  local ready_gpu_nodes
  ready_gpu_nodes="$(kubectl get nodes -l "${GPU_LABEL}" \
    -o jsonpath='{range .items[?(@.status.conditions[-1].type=="Ready")]}{.status.conditions[-1].status}{"\n"}{end}' \
    2>/dev/null | grep -c '^True$' || true)"

  if [[ "${ready_gpu_nodes}" -lt 1 ]]; then
    log_fail "No Ready node found with label '${GPU_LABEL}'"
  else
    log_pass "${ready_gpu_nodes} Ready GPU node(s) found with label '${GPU_LABEL}'"
  fi
}

# --- Check 2: nvidia.com/gpu present in .status.allocatable on at least one node ---
# This is the actual proof the device plugin is working: a GPU node with no
# device plugin never advertises the resource, even though the node exists.

check_gpu_allocatable() {
  local nodes_with_allocatable
  nodes_with_allocatable="$(kubectl get nodes -l "${GPU_LABEL}" -o json 2>/dev/null \
    | jq -r '.items[] | select(.status.allocatable["nvidia.com/gpu"] != null) | .metadata.name' \
    | wc -l | tr -d ' ')"

  if [[ "${nodes_with_allocatable}" -lt 1 ]]; then
    log_fail "No node advertises nvidia.com/gpu in .status.allocatable (device plugin not working)"
  else
    log_pass "${nodes_with_allocatable} node(s) advertise nvidia.com/gpu in .status.allocatable"
  fi
}

# --- Check 3: nvidia-device-plugin DaemonSet has all desired pods ready ---

check_device_plugin_daemonset() {
  local ds_json
  if ! ds_json="$(kubectl get daemonset -n "${DEVICE_PLUGIN_NAMESPACE}" \
    -l "app.kubernetes.io/name=${DEVICE_PLUGIN_RELEASE}" -o json 2>/dev/null)"; then
    log_fail "Unable to query DaemonSets in namespace '${DEVICE_PLUGIN_NAMESPACE}'"
    return
  fi

  local ds_count
  ds_count="$(echo "${ds_json}" | jq '.items | length')"
  if [[ "${ds_count}" -lt 1 ]]; then
    log_fail "No '${DEVICE_PLUGIN_RELEASE}' DaemonSet found in namespace '${DEVICE_PLUGIN_NAMESPACE}'"
    return
  fi

  local desired ready name
  name="$(echo "${ds_json}" | jq -r '.items[0].metadata.name')"
  desired="$(echo "${ds_json}" | jq -r '.items[0].status.desiredNumberScheduled')"
  ready="$(echo "${ds_json}" | jq -r '.items[0].status.numberReady')"

  if [[ "${desired}" -eq 0 ]]; then
    log_warn "DaemonSet '${name}' has desiredNumberScheduled=0 (no GPU node currently present to schedule onto)"
  elif [[ "${ready}" -lt "${desired}" ]]; then
    log_fail "DaemonSet '${name}' not fully ready: ${ready}/${desired} pods ready"
  else
    log_pass "DaemonSet '${name}' fully ready: ${ready}/${desired} pods ready"
  fi
}

main() {
  check_gpu_nodepool
  check_gpu_allocatable
  check_device_plugin_daemonset

  echo ""
  if [[ "${FAILED}" -eq 0 ]]; then
    echo -e "${GREEN}All checks passed.${NC}"
  else
    echo -e "${RED}One or more checks failed.${NC}"
  fi
  exit "${FAILED}"
}

main "$@"
