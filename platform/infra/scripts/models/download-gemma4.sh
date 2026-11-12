#!/usr/bin/env bash
set -euo pipefail
#
# download-gemma4.sh - HuggingFace -> S3 pipeline for Gemma-4-26B-A4B-NVFP4
#
# [UPDATED PER OPUS REVIEW] - Script only. Not yet executed. Do not run
# --action download/upload/all against real HF/S3 endpoints until this has
# been reviewed (RFPB-196 Phase 1).
#
# Ticket:  RFPB-196 - Gemma4 inference on KServe (dev)
# Model:   nvidia/Gemma-4-26B-A4B-NVFP4 (NVFP4 4-bit quant, ~15-20GB, likely gated)
# Target:  s3://mum-s3-mlops-rfp-builder-dev/models/gemma4-26b-nvfp4/
# Region:  ap-south-1
# Profile: negd-iam (bare IAM-user profile — do NOT wrap with aws2-wrap)
#
# NOTE: mum-s3-mlops-rfp-builder-dev is a dedicated MLOps bucket created by
# Phase 0 Terraform (foundation project) — not the Terraform state bucket.
# This script writes under a models/ prefix in that bucket per RFPB-196
# instructions; it never creates/deletes the bucket itself. Flag this
# bucket choice for review before first real run.
#
# Usage:
#   ./download-gemma4.sh --action check    [options]   # preflight only
#   ./download-gemma4.sh --action download [options]   # Pass 1: HF -> local
#   ./download-gemma4.sh --action upload   [options]   # Pass 2: local -> S3
#   ./download-gemma4.sh --action verify   [options]   # Pass 3: S3 -> local test download
#   ./download-gemma4.sh --action all      [options]   # all three passes
#
# Options:
#   --local-dir <path>       Local download dir (default: /tmp/gemma4-download-<ts>)
#   --profile <name>         AWS profile (default: negd-iam)
#   --region <region>        AWS region (default: ap-south-1)
#   --bucket <name>          S3 bucket (default: mum-s3-mlops-rfp-builder-dev)
#   --prefix <path>          S3 key prefix (default: models/gemma4-26b-nvfp4)
#   --checksum-sample <N>    Verify only N files' checksums post-upload (default: 0 = all)
#   --max-retries <N>        Retry count for network ops (default: 3)
#   --kserve-role-arn <arn>  IRSA role ARN to simulate s3:GetObject against (opt)
#   --yes                    Non-interactive confirm for destructive rollback
#   --dry-run                Print commands without executing network/S3 side effects
#   -h, --help                Show this help
#
# Prerequisites:
#   - awscli v2 (>= 2.13, for `--checksum-algorithm` on s3 sync/cp)
#   - huggingface_hub CLI: pip install -U "huggingface_hub[cli]"
#   - python3 (hex/base64 checksum conversion)
#   - sha256sum (Linux) or shasum (macOS)
#
# HuggingFace token setup (if HF_TOKEN is unset, `download`/`all` will stop,
# print these steps, and exit 1 instead of guessing):
#   1. Accept model terms: https://huggingface.co/nvidia/Gemma-4-26B-A4B-NVFP4
#   2. Create a read token: https://huggingface.co/settings/tokens
#   3. Either: export HF_TOKEN=<token> before running, then re-run
#      --action download, OR download locally yourself and re-run with
#      --action upload --local-dir <path>:
#        huggingface-cli download nvidia/Gemma-4-26B-A4B-NVFP4 \
#          --local-dir /tmp/gemma4-manual-download --token <token>
#
# SECURITY: HF_TOKEN is read from the environment only. There is no
# --hf-token CLI flag — a token passed as a CLI arg is visible to any other
# user on the host via `ps`.

# ---- cfg ----
readonly SCRIPT_NAME="$(basename "$0")"
readonly TIMESTAMP="$(date -u +%Y%m%dT%H%M%SZ)"

readonly MODEL_REPO="nvidia/Gemma-4-26B-A4B-NVFP4"
readonly MODEL_SLUG="gemma4-26b-nvfp4"
DEFAULT_REGION="ap-south-1"
DEFAULT_PROFILE="negd-iam"
DEFAULT_BUCKET="mum-s3-mlops-rfp-builder-dev"
DEFAULT_PREFIX="models/${MODEL_SLUG}"

ACTION="all"
LOCAL_DIR="/tmp/gemma4-download-${TIMESTAMP}"
AWS_PROFILE_NAME="${DEFAULT_PROFILE}"
AWS_REGION="${DEFAULT_REGION}"
S3_BUCKET="${DEFAULT_BUCKET}"
S3_PREFIX="${DEFAULT_PREFIX}"
HF_TOKEN="${HF_TOKEN:-}"
CHECKSUM_SAMPLE=0
MAX_RETRIES=3
RETRY_WAIT=15
KSERVE_ROLE_ARN=""
ASSUME_YES="false"
DRY_RUN="false"

# ---- cleanup ----
CLEANUP_PATHS=()
cleanup() {
  local p
  for p in "${CLEANUP_PATHS[@]:-}"; do
    [[ -n "${p}" && -e "${p}" ]] && rm -rf "${p}"
  done
}
trap cleanup EXIT

# ---- logging ----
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
  sed -n '2,60p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
}

# ---- arg parsing ----
while [[ $# -gt 0 ]]; do
  case "$1" in
    --action) ACTION="$2"; shift 2 ;;
    --local-dir) LOCAL_DIR="$2"; shift 2 ;;
    --profile) AWS_PROFILE_NAME="$2"; shift 2 ;;
    --region) AWS_REGION="$2"; shift 2 ;;
    --bucket) S3_BUCKET="$2"; shift 2 ;;
    --prefix) S3_PREFIX="$2"; shift 2 ;;
    --checksum-sample) CHECKSUM_SAMPLE="$2"; shift 2 ;;
    --max-retries) MAX_RETRIES="$2"; shift 2 ;;
    --kserve-role-arn) KSERVE_ROLE_ARN="$2"; shift 2 ;;
    --yes) ASSUME_YES="true"; shift ;;
    --dry-run) DRY_RUN="true"; shift ;;
    -h|--help) usage ;;
    *) log_error "Unknown option: $1"; usage ;;
  esac
done

readonly valid_actions=("check" "download" "upload" "verify" "all")
if [[ ! " ${valid_actions[*]} " =~ " ${ACTION} " ]]; then
  log_error "Invalid --action '${ACTION}'. Must be one of: ${valid_actions[*]}"
  exit 1
fi

readonly S3_URI="s3://${S3_BUCKET}/${S3_PREFIX}/"

# ---- helpers ----
retry() {
  local desc="$1"; shift
  local attempt
  for ((attempt = 1; attempt <= MAX_RETRIES; attempt++)); do
    if "$@"; then
      return 0
    fi
    log_warn "${desc} failed (attempt ${attempt}/${MAX_RETRIES})"
    if (( attempt < MAX_RETRIES )); then
      sleep "${RETRY_WAIT}"
    fi
  done
  log_error "${desc} failed after ${MAX_RETRIES} attempts"
  return 1
}

sha256_file() {
  local f="$1"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "${f}" | awk '{print $1}'
  else
    shasum -a 256 "${f}" | awk '{print $1}'
  fi
}

hex_to_b64() {
  python3 -c "import sys, base64; print(base64.b64encode(bytes.fromhex(sys.argv[1])).decode())" "$1"
}

aws_cmd() { aws --profile "${AWS_PROFILE_NAME}" --region "${AWS_REGION}" "$@"; }

# `aws s3 ls --recursive --summarize` total bytes; empty on parse failure (caller must handle).
s3_total_bytes() {
  aws_cmd s3 ls "$1" --recursive --summarize 2>/dev/null | grep 'Total Size' | awk '{print $3}'
}

confirm_or_abort() {
  local prompt="$1"
  if [[ "${ASSUME_YES}" == "true" ]]; then
    return 0
  fi
  read -r -p "${prompt} [y/N] " reply
  [[ "${reply}" =~ ^[Yy]$ ]]
}

# ---- preflight ----
do_check() {
  log_info "Preflight checks"
  local ok="true"

  for bin in aws python3; do
    if ! command -v "${bin}" >/dev/null 2>&1; then
      log_error "Required binary '${bin}' not found in PATH"
      ok="false"
    fi
  done
  if ! command -v sha256sum >/dev/null 2>&1 && ! command -v shasum >/dev/null 2>&1; then
    log_error "Neither sha256sum nor shasum found in PATH"
    ok="false"
  fi
  if ! command -v huggingface-cli >/dev/null 2>&1; then
    log_warn "huggingface-cli not found. Install with: pip install -U \"huggingface_hub[cli]\""
    [[ "${ACTION}" == "download" || "${ACTION}" == "all" ]] && ok="false"
  fi

  if command -v aws >/dev/null 2>&1; then
    local aws_ver
    aws_ver="$(aws --version 2>&1 | sed -n 's#^aws-cli/\([0-9.]*\).*#\1#p')"
    local major minor
    major="$(cut -d. -f1 <<< "${aws_ver}")"
    minor="$(cut -d. -f2 <<< "${aws_ver}")"
    if [[ -z "${major}" ]] || (( major < 2 )) || { (( major == 2 )) && (( minor < 13 )); }; then
      log_error "awscli ${aws_ver:-unknown} too old for --checksum-algorithm (need >= 2.13)"
      ok="false"
    else
      log_info "awscli ${aws_ver} OK"
    fi
  fi

  if command -v aws >/dev/null 2>&1; then
    local identity
    if identity="$(aws_cmd sts get-caller-identity --output json 2>&1)"; then
      log_success "AWS profile '${AWS_PROFILE_NAME}' authenticated: $(echo "${identity}" | python3 -c 'import sys,json; d=json.load(sys.stdin); print(d["Arn"])')"
    else
      log_error "Cannot authenticate with profile '${AWS_PROFILE_NAME}': ${identity}"
      ok="false"
    fi

    if aws_cmd s3api head-bucket --bucket "${S3_BUCKET}" >/dev/null 2>&1; then
      log_success "Bucket '${S3_BUCKET}' exists and is reachable"
    else
      log_error "Bucket '${S3_BUCKET}' does not exist or is not reachable with profile '${AWS_PROFILE_NAME}'."
      log_error "This bucket is Terraform-managed by the foundation project (Phase 0). Do not create it ad hoc — fix via Terraform if missing."
      ok="false"
    fi
  fi

  if [[ "${ok}" != "true" ]]; then
    log_error "Preflight failed. Fix the above before proceeding."
    exit 1
  fi
  log_success "Preflight OK"
}

# ---- HF token gate ----
print_hf_instructions() {
  cat >&2 <<EOF

HF_TOKEN is not set. This model is likely gated on HuggingFace.

  1. Accept the model terms:
       https://huggingface.co/${MODEL_REPO}
  2. Generate a read token:
       https://huggingface.co/settings/tokens
  3. Either:
       a) export HF_TOKEN=<token> and re-run:
            ${SCRIPT_NAME} --action download
       b) download it yourself and hand off to this script for the S3 upload:
            huggingface-cli download ${MODEL_REPO} \\
              --local-dir /tmp/gemma4-manual-download --token <token>
            ${SCRIPT_NAME} --action upload --local-dir /tmp/gemma4-manual-download

No download was attempted. Treating this as a failure (exit 1) so CI does
not report success on a no-op.
EOF
}

# ---- Pass 1: HF -> local ----
do_download() {
  if [[ -z "${HF_TOKEN}" ]]; then
    print_hf_instructions
    log_error "HF_TOKEN not set. Aborting download (exit 1)."
    exit 1
  fi

  if [[ -e "${LOCAL_DIR}" && ! -d "${LOCAL_DIR}" ]]; then
    log_error "LOCAL_DIR '${LOCAL_DIR}' exists and is not a directory"
    exit 1
  fi
  mkdir -p "${LOCAL_DIR}"
  log_info "Pass 1: downloading ${MODEL_REPO} -> ${LOCAL_DIR}"

  if [[ "${DRY_RUN}" == "true" ]]; then
    log_info "[DRY-RUN] Would run: huggingface-cli download ${MODEL_REPO} --local-dir ${LOCAL_DIR} --token *** --max-workers 4"
  else
    retry "HuggingFace download" huggingface-cli download "${MODEL_REPO}" \
      --local-dir "${LOCAL_DIR}" \
      --token "${HF_TOKEN}" \
      --max-workers 4
  fi

  local file_count total_size
  file_count="$(find "${LOCAL_DIR}" -type f | wc -l | tr -d ' ')"
  total_size="$(du -sh "${LOCAL_DIR}" 2>/dev/null | awk '{print $1}')"
  log_info "Downloaded ${file_count} files, ${total_size} total, to ${LOCAL_DIR}"

  log_info "Generating checksum manifest (MANIFEST.sha256)"
  [[ -f "${LOCAL_DIR}/MANIFEST.sha256" ]] && log_warn "Overwriting existing manifest at ${LOCAL_DIR}/MANIFEST.sha256"
  local manifest_tmp="${LOCAL_DIR}/MANIFEST.sha256.tmp"
  CLEANUP_PATHS+=("${manifest_tmp}")
  : > "${manifest_tmp}"
  while IFS= read -r -d '' f; do
    printf '%s  %s\n' "$(sha256_file "${f}")" "${f#"${LOCAL_DIR}"/}" >> "${manifest_tmp}"
  done < <(find "${LOCAL_DIR}" -type f ! -name 'MANIFEST.sha256' ! -name 'MANIFEST.sha256.tmp' -print0)
  # Atomic move: avoids a truncated/partial manifest if interrupted mid-write.
  mv "${manifest_tmp}" "${LOCAL_DIR}/MANIFEST.sha256"

  log_success "Pass 1 complete: ${file_count} files, ${total_size}, manifest at ${LOCAL_DIR}/MANIFEST.sha256"
}

# ---- Pass 2: local -> S3 ----
rollback_upload() {
  log_warn "Rolling back partial upload at ${S3_URI}"
  local objects
  objects="$(aws_cmd s3 ls "${S3_URI}" --recursive 2>/dev/null | wc -l | tr -d ' ')"
  log_warn "This will delete ${objects} object(s) under ${S3_URI}"
  if ! confirm_or_abort "Confirm rollback delete of ${S3_URI}?"; then
    log_error "Rollback aborted by operator. Partial upload left in place for manual cleanup: ${S3_URI}"
    return 1
  fi
  aws_cmd s3 rm "${S3_URI}" --recursive
  log_success "Rollback complete: removed ${objects} object(s) from ${S3_URI}"
}

do_upload() {
  if [[ ! -d "${LOCAL_DIR}" ]]; then
    log_error "Local dir '${LOCAL_DIR}' not found. Run --action download first, or pass --local-dir for a manual download."
    exit 1
  fi

  log_info "Pass 2: uploading ${LOCAL_DIR} -> ${S3_URI}"
  local sync_args=(s3 sync "${LOCAL_DIR}" "${S3_URI}" --checksum-algorithm SHA256)
  [[ "${DRY_RUN}" == "true" ]] && sync_args+=(--dryrun)

  if ! retry "S3 upload" aws_cmd "${sync_args[@]}"; then
    [[ "${DRY_RUN}" == "true" ]] || rollback_upload
    exit 1
  fi

  if [[ "${DRY_RUN}" == "true" ]]; then
    log_info "[DRY-RUN] Skipping post-upload verification"
    return 0
  fi

  local local_count remote_count remote_bytes
  local_count="$(find "${LOCAL_DIR}" -type f | wc -l | tr -d ' ')"
  remote_count="$(aws_cmd s3 ls "${S3_URI}" --recursive | wc -l | tr -d ' ')"
  remote_bytes="$(s3_total_bytes "${S3_URI}")"
  [[ -z "${remote_bytes}" ]] && log_warn "Could not parse remote total size from 'aws s3 ls --summarize' output"

  log_info "Local:  ${local_count} files"
  log_info "Remote: ${remote_count} objects, ${remote_bytes:-unknown} bytes"
  if [[ "${local_count}" != "${remote_count}" ]]; then
    log_error "Object count mismatch: local=${local_count} remote=${remote_count}"
    exit 1
  fi
  log_success "Object counts match (${remote_count})"

  log_info "Verifying checksums (sample: $([[ ${CHECKSUM_SAMPLE} -eq 0 ]] && echo all || echo "${CHECKSUM_SAMPLE}") files)"
  local checked=0 mismatches=0
  while IFS=' ' read -r local_hex rel_path; do
    if [[ ${CHECKSUM_SAMPLE} -gt 0 && ${checked} -ge ${CHECKSUM_SAMPLE} ]]; then
      break
    fi
    local key="${S3_PREFIX}/${rel_path}"
    local remote_b64 local_b64
    remote_b64="$(aws_cmd s3api head-object --bucket "${S3_BUCKET}" --key "${key}" \
      --checksum-mode ENABLED --query 'ChecksumSHA256' --output text 2>/dev/null || echo "")"
    if ! local_b64="$(hex_to_b64 "${local_hex}")"; then
      log_error "  Failed to convert local checksum for ${rel_path} (bad manifest entry)"
      mismatches=$((mismatches + 1))
      checked=$((checked + 1))
      continue
    fi
    if [[ -z "${remote_b64}" || "${remote_b64}" == "None" ]]; then
      log_warn "  No SHA256 checksum recorded for ${key} (skipped)"
    elif [[ "${remote_b64}" != "${local_b64}" ]]; then
      log_error "  Checksum mismatch: ${rel_path}"
      mismatches=$((mismatches + 1))
    fi
    checked=$((checked + 1))
  done < "${LOCAL_DIR}/MANIFEST.sha256"

  if (( mismatches > 0 )); then
    log_error "Pass 2 FAILED: ${mismatches}/${checked} checksum mismatch(es). Corrupt weights must not be left in S3."
    rollback_upload
    exit 1
  fi
  log_success "Pass 2 complete: ${remote_count} objects uploaded, ${checked} checksum(s) verified, 0 mismatches"
}

# ---- Pass 3: S3 -> local test download / accessibility ----
do_verify() {
  log_info "Pass 3: S3 accessibility test for ${S3_URI}"

  local total_count total_bytes
  total_count="$(aws_cmd s3 ls "${S3_URI}" --recursive | wc -l | tr -d ' ')"
  total_bytes="$(s3_total_bytes "${S3_URI}")"
  [[ -z "${total_bytes}" ]] && log_warn "Could not parse total size from 'aws s3 ls --summarize' output"
  if [[ "${total_count}" -eq 0 ]]; then
    log_error "No objects found under ${S3_URI}. Run --action upload first."
    exit 1
  fi
  log_info "S3 object count: ${total_count}, total size: ${total_bytes:-unknown} bytes"

  local test_key test_dir test_file
  test_key="$(aws_cmd s3 ls "${S3_URI}" --recursive | head -1 | awk '{print $4}')"
  test_dir="$(mktemp -d /tmp/gemma4-s3-verify.XXXXXX)"
  CLEANUP_PATHS+=("${test_dir}")
  test_file="${test_dir}/$(basename "${test_key}")"

  log_info "Test-downloading s3://${S3_BUCKET}/${test_key}"
  if [[ "${DRY_RUN}" == "true" ]]; then
    log_info "[DRY-RUN] Would run: aws s3 cp s3://${S3_BUCKET}/${test_key} ${test_file}"
  else
    retry "S3 test download" aws_cmd s3 cp "s3://${S3_BUCKET}/${test_key}" "${test_file}"
    log_success "Test file downloaded ($(du -h "${test_file}" | awk '{print $1}')) — bucket/prefix is accessible with profile '${AWS_PROFILE_NAME}'"
    rm -rf "${test_dir}"
  fi

  if [[ -n "${KSERVE_ROLE_ARN}" ]]; then
    log_info "Simulating s3:GetObject for IRSA role ${KSERVE_ROLE_ARN}"
    local sim_result
    sim_result="$(aws_cmd iam simulate-principal-policy \
      --policy-source-arn "${KSERVE_ROLE_ARN}" \
      --action-names s3:GetObject \
      --resource-arns "arn:aws:s3:::${S3_BUCKET}/${S3_PREFIX}/*" \
      --query 'EvaluationResults[0].EvalDecision' --output text 2>&1 || echo "SimulationFailed")"
    if [[ "${sim_result}" == "allowed" ]]; then
      log_success "IRSA role can s3:GetObject on ${S3_URI}"
    else
      log_warn "IRSA role simulation result: ${sim_result} (verify manually against scripts/security/iam-access/EKS-N-AWS-ACCESS-SCOPES.md)"
    fi
  else
    log_warn "No --kserve-role-arn given; skipping IRSA simulation. Cross-check the dev-ai-inference IRSA role manually."
  fi

  log_success "Pass 3 complete: ${total_count} objects, ${total_bytes:-unknown} bytes accessible at ${S3_URI}"
}

# ---- main ----
main() {
  log_warn "[UPDATED PER OPUS REVIEW] — script created for RFPB-196, not yet run against real endpoints"
  log_info "Action:  ${ACTION}"
  log_info "Model:   ${MODEL_REPO}"
  log_info "Local:   ${LOCAL_DIR}"
  log_info "S3:      ${S3_URI}"
  log_info "Profile: ${AWS_PROFILE_NAME}  Region: ${AWS_REGION}"
  [[ "${DRY_RUN}" == "true" ]] && log_warn "DRY-RUN mode: no download/upload side effects"

  case "${ACTION}" in
    check)    do_check ;;
    download) do_check; do_download ;;
    upload)   do_check; do_upload ;;
    verify)   do_check; do_verify ;;
    all)      do_check; do_download; do_upload; do_verify ;;
  esac
}

main
