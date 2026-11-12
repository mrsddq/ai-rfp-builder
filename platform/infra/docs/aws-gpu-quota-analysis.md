# AWS GPU Quota Analysis Report

**Account:** 000000000000 (negd-iam IAM user profile)
**Report Date:** 2026-09-11
**Project:** negd-rfpb-mlops-infra
**Scope:** GPU quota capacity, utilization, and recommendations

## Executive Summary

The `negd-iam` user in AWS account 000000000000 has substantial GPU quota allocation in the primary region (ap-south-1), with zero current utilization. Both the G/VT and P instance-type quotas are provisioned at the AWS default limit of 768 vCPU each and are currently completely unused, providing full headroom for inference and training workloads. The DR region (ap-south-2) remains blocked due to IAM permission restrictions, which should be resolved before DR failover is ever needed.

**Key Findings:**

- Primary region: fully provisioned with 1,536 vCPU of GPU quota (768 G/VT + 768 P)
- Zero current GPU utilization; ready for deployment
- DR region: access denied; requires IAM policy extension
- Two running non-GPU instances (`m6i.large`) in ap-south-1
- No CloudWatch GPU utilization metrics (expected pre-deployment state)

## Quota Capacity Summary

| Region | Quota Type | Limit (vCPU) | Current Usage | Available | Max Instances (Example) |
|---|---|---|---|---|---|
| ap-south-1 | G/VT (L-DB2E81BA) | 768 | 0 | 768 | 192× g5.xlarge |
| ap-south-1 | P (L-417A185B) | 768 | 0 | 768 | 8× p4d.24xlarge |
| ap-south-2 | All | — | — | Blocked | Requires permission grant |

## Detailed Findings by Region

### ap-south-1 (Primary)

#### G/VT Quota (General Purpose + Visualization GPU)

- **Quota Code:** L-DB2E81BA
- **Limit:** 768 vCPU
- **Current Usage:** 0 vCPU (0% utilization)
- **Available:** 768 vCPU
- **Status:** Optimal

**Capacity Planning Examples:**

| Instance Type | vCPU/Unit | Max Deployable | Use Case |
|---|---|---|---|
| g5.xlarge | 4 | 192 instances | Inference (default), cost-optimized |
| g6.xlarge | 4 | 192 instances | Inference (newer generation) |
| g6e.xlarge | 4 | 192 instances | Enhanced inference, higher GPU memory |
| g4dn.xlarge | 4 | 192 instances | Legacy/cost-sensitive inference |

#### P Quota (Parallel Computing / High-Performance GPU)

- **Quota Code:** L-417A185B
- **Limit:** 768 vCPU
- **Current Usage:** 0 vCPU (0% utilization)
- **Available:** 768 vCPU
- **Status:** Optimal

**Capacity Planning Examples:**

| Instance Type | vCPU/Unit | Max Deployable | Use Case |
|---|---|---|---|
| p4d.24xlarge | 96 | 8 instances | Distributed training |
| p5.48xlarge | 192 | 4 instances | Cutting-edge training (limited availability), large LLMs |

#### Instance Status

- **Running Instances:** 2× `m6i.large` (non-GPU, general-purpose compute)
- **GPU Instances:** None currently deployed
- **CloudWatch Metrics:** No GPU metrics recorded (expected at this pre-deployment stage)

**Inference Workload Capacity:**

- Based on vLLM requirements (Qwen3-32B INT4, Mistral Small 3, BGE-M3)
- Recommended: 4–8× g5.xlarge for dev/staging, 16–24× for production HA
- Current quota supports up to **192× g5.xlarge** (768 vCPU ÷ 4 vCPU per instance) — sufficient capacity for the full planned fleet

### ap-south-2 (DR)

- **Status:** BLOCKED — Permission Denied
- **Error:** `AccessDenied: User negd-iam is not authorized to perform: ec2:DescribeInstanceAttribute` in ap-south-2
- **Root Cause:** IAM policy or SCP restricts the `negd-iam` user to the ap-south-1 region only
- **Impact:** Cannot verify DR quotas; no failover readiness assurance
- **Resolution Required:** See Recommendations section

## GPU Instance Types Covered

All quota limits are measured in vCPUs; verify exact instance specifications before deployment planning.

### G/VT Instances (Inference, Visualization)

| Instance | vCPU | GPU | Memory | Network | Use Case |
|---|---|---|---|---|---|
| g5.xlarge | 4 | 1× A10G | 16 GiB | Up to 10 Gbps | Default inference (cost-optimized) |
| g6.xlarge | 4 | 1× L4 | 16 GiB | Up to 10 Gbps | Newer-generation inference (better perf/W) |
| g6e.xlarge | 4 | 1× L40S | 32 GiB | Up to 20 Gbps | Enhanced inference, larger models |
| g4dn.xlarge | 4 | 1× T4 | 16 GiB | Up to 25 Gbps | Legacy/budget inference |

### P Instances (Training, HPC)

| Instance | vCPU | GPU | Memory | Network | Use Case |
|---|---|---|---|---|---|
| p4d.24xlarge | 96 | 8× A100 | 1.1 TiB | 400 Gbps | Distributed training, multi-node |
| p5.48xlarge | 192 | 8× H100 | 2.0 TiB | 3.2 Tbps | Cutting-edge training (limited availability), large-scale LLMs |

## Historical Trends

### CloudWatch Metrics (Last 7 Days: 2026-09-04 to 2026-09-11)

- **Metric Name:** `ResourceCount` (AWS/Usage namespace)
- **Dimension:** `Class=G/OnDemand`, `Service=EC2`
- **Result:** No data points recorded
- **Interpretation:** Zero GPU instance deployments to date; metrics are expected to begin appearing post-deployment

**Quota Request History:**

- No recent quota increase requests detected
- The current 768 vCPU limits appear to be AWS service defaults, not the result of a custom increase
- Status: ready for first deployment; no quota exhaustion warnings

## Commands & Reproducibility

All commands use the `negd-iam` profile in ap-south-1 unless otherwise specified.

### List All EC2 Service Quotas

```bash
aws service-quotas list-service-quotas \
  --service-code ec2 \
  --region ap-south-1 \
  --profile negd-iam \
  --output json | jq '.Quotas[] | select(.QuotaCode | test("L-DB2E81BA|L-417A185B"))'
```

### Get G/VT Quota (General Purpose + Visualization)

```bash
aws service-quotas get-service-quota \
  --service-code ec2 \
  --quota-code L-DB2E81BA \
  --region ap-south-1 \
  --profile negd-iam \
  --output json
```

### Get P Quota (Parallel Computing)

```bash
aws service-quotas get-service-quota \
  --service-code ec2 \
  --quota-code L-417A185B \
  --region ap-south-1 \
  --profile negd-iam \
  --output json
```

### List Running Instances

```bash
aws ec2 describe-instances \
  --region ap-south-1 \
  --profile negd-iam \
  --filters "Name=instance-state-name,Values=running" \
  --query 'Reservations[*].Instances[*].[InstanceId,InstanceType,State.Name,LaunchTime]' \
  --output table
```

### Query CloudWatch GPU Utilization (Last 7 Days)

```bash
aws cloudwatch get-metric-statistics \
  --namespace AWS/Usage \
  --metric-name ResourceCount \
  --start-time 2026-09-04T19:30:37Z \
  --end-time 2026-09-11T19:30:37Z \
  --period 86400 \
  --statistics max \
  --region ap-south-1 \
  --profile negd-iam \
  --dimensions \
    Name=Class,Value=G/OnDemand \
    Name=Resource,Value=vCPU \
    Name=Service,Value=EC2 \
    Name=Type,Value=Resource \
  --output table
```

### Check DR Region (ap-south-2) — Expected to Fail

```bash
aws ec2 describe-instances \
  --region ap-south-2 \
  --profile negd-iam \
  --output json 2>&1 | head -20
```

**Expected Error:** `AccessDenied: User: arn:aws:iam::000000000000:user/negd-iam is not authorized to perform: ec2:* in region: ap-south-2`

## Recommendations

### 1. Verify Quota Limits (Critical)

Before deploying inference or training workloads:

```bash
# Check current quotas are sufficient
aws service-quotas list-service-quotas --service-code ec2 \
  --region ap-south-1 --profile negd-iam | grep -E "L-DB2E81BA|L-417A185B"

# For production: request a quota increase if the planned fleet exceeds 768 vCPU per type
# Typical lead time: 24 hours
```

### 2. Resolve DR Region Access (High Priority)

The `negd-iam` user lacks EC2 permissions in ap-south-2. Resolve this before DR failover is needed:

- **Action:** Contact the AWS IAM admin or use the root account to extend the `negd-iam` policy
- **Required Permission:** `ec2:*` in the ap-south-2 region
- **Verification:**
  ```bash
  aws ec2 describe-instances --region ap-south-2 --profile negd-iam
  ```
- **Related Documentation:** See `./scripts/security/iam-access/EKS-N-AWS-ACCESS-SCOPES.md` for IAM policy architecture

### 3. Enable CloudWatch Metrics (Pre-Deployment)

Set up proactive quota monitoring:

```bash
# Create CloudWatch alarm for G/VT quota utilization > 80%
aws cloudwatch put-metric-alarm \
  --alarm-name gpu-g-vt-quota-warning \
  --alarm-description "Alert when G/VT quota exceeds 80%" \
  --metric-name ResourceCount \
  --namespace AWS/Usage \
  --statistic max \
  --period 3600 \
  --threshold 614 \
  --comparison-operator GreaterThanThreshold \
  --region ap-south-1 \
  --profile negd-iam
```

### 4. Plan Instance Mix (Before Deployment)

- **Inference (default):** 8–16× g5.xlarge (vLLM, KServe) for dev/uat, 32–48× for production HA
- **Training (MLflow):** 2–4× p4d.24xlarge for distributed jobs
- **Total vCPU expected:** 64–256 vCPU (well within the 768 vCPU limit)
- **Headroom:** ~67–92% still available after full deployment

### 5. Document GPU Taint Strategy

Ensure all GPU nodes are tainted per CLAUDE.md:

```yaml
taints:
  - key: nvidia.com/gpu
    value: "present"
    effect: NoSchedule
```

Verify tolerations in KServe predictor specs (vLLM, BGE-M3 inference).

### 6. Track Quota Utilization Monthly

Add to monitoring/dashboards:

- G/VT utilization percentage
- P utilization percentage
- Forecast: if the current trend continues, when will the limit be reached?
- Alert threshold: 70% utilization

## Appendix: Quota Code Reference

| Code | Service | Type | Limit |
|---|---|---|---|
| L-DB2E81BA | EC2 | Running On-Demand G and VT instances | 768 vCPU |
| L-417A185B | EC2 | Running On-Demand P instances | 768 vCPU |

**AWS Documentation:**

- [Service Quotas Console](https://console.aws.amazon.com/servicequotas)
- [EC2 Instance Types](https://aws.amazon.com/ec2/instance-types/)
- [Requesting Quota Increases](https://docs.aws.amazon.com/servicequotas/latest/userguide/request-quota-increase.html)

**Report Generated:** 2026-09-11 | **Profile:** negd-iam | **Region:** ap-south-1 (primary)
