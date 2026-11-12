# RFP Builder Dev Environment — Scaling Guide

## Overview

This guide covers cost optimization for the NeGD RFP Builder development Kubernetes cluster in AWS (ap-south-1, dev account 000000000000).

**Current Setup:**
- **Cluster:** EKS 1.29+, Karpenter-managed
- **Region:** ap-south-1
- **Environment:** dev (non-production)
- **Node scaling:** Karpenter consolidates nodes when pods scale down

---

## 📊 Cost Analysis

### Current Baseline (Everything Running)
| Service Category | Replicas | Daily Cost | Monthly Cost | Annual Cost |
|---|---|---|---|---|
| **Platform Apps** | 4 | $8.00 | $240 | $2,920 |
| **Monitoring Stack** | 13 | $12.00 | $360 | $4,380 |
| **CI/CD (Jenkins)** | 1 | $2.00 | $60 | $730 |
| **Gateway (APISIX)** | 3 | $3.00 | $90 | $1,095 |
| **Cert-Manager** | 3 | $1.50 | $45 | $548 |
| **Ingress Controller** | 1 | $0.80 | $24 | $292 |
| **Secrets Operator** | 3 | $1.50 | $45 | $548 |
| **KServe Controller** | 1 | $0.50 | $15 | $183 |
| **Valkey Cache** | 1 | $2.00 | $60 | $730 |
| **OpenSearch Dashboard** | 1 | $2.50 | $75 | $913 |
| **ClickHouse Operator** | 1 | $2.00 | $60 | $730 |
| **TOTAL** | **35** | **$35.80** | **$1,074** | **$13,049** |

### Running Essential Services (Always On)
| Service | Type | Replicas | Storage | Role |
|---|---|---|---|---|
| **Qdrant** | StatefulSet | 1 | PVC | Vector database (required) |
| **OpenSearch Cluster** | StatefulSet | 3 | PVC | Search/analytics (required) |
| **Karpenter** | Deployment | 1 | — | Node scaling (cluster infra) |
| **AWS Load Balancer** | Deployment | 2 | — | ALB/ingress (cluster infra) |
| **AWS EBS CSI** | DaemonSet | — | — | Storage driver (cluster infra) |
| **CoreDNS** | DaemonSet | 2 | — | Service discovery (cluster infra) |
| **System Operators** | Various | — | — | Infrastructure (cluster infra) |

---

## 🎯 Scaling Profiles

### Profile: `light` (App-Only)
**Best for:** Feature development, local testing

**Services scaled to 0:**
- All 4 RFP platform apps (api, extraction, retrieval, web)

**Services running:**
- All data layer (Qdrant, OpenSearch, Valkey)
- All system infrastructure (Karpenter, AWS controllers, operators)

**Cost impact:** $8.00/day savings ($245/month, $2,920/year)

**Node reduction:** 5-7 nodes → 3-4 nodes

**Use case:**
```bash
./scale-dev.sh down light   # Stop apps, keep databases
# ... develop locally ...
./scale-dev.sh up light     # Restore apps
```

---

### Profile: `medium` (App + Monitoring)
**Best for:** Testing with basic observability

**Services scaled to 0:**
- 4 platform apps
- 10 monitoring/logging/tracing services (Loki, Prometheus, Grafana, Tempo, OTEL)

**Services running:**
- Data layer (Qdrant, OpenSearch, Valkey)
- System infrastructure
- Alertmanager (for critical alerts)

**Cost impact:** $20.00/day savings ($600/month, $7,300/year)

**Node reduction:** 5-7 nodes → 2-3 nodes

**Use case:**
```bash
./scale-dev.sh down medium  # Reduce to data + minimal monitoring
./scale-dev.sh up medium    # Restore apps + monitoring
```

---

### Profile: `full` (Maximum Savings)
**Best for:** Overnight shutdown, cost optimization

**Services scaled to 0:**
- 4 platform apps
- 13 monitoring/logging services (all of observability stack)
- 1 CI/CD (Jenkins)
- 3 gateway services (APISIX, controller, etcd)
- 3 cert-manager services
- 1 ingress controller (NGINX)
- 3 external-secrets services
- 1 KServe controller
- 1 Valkey cache
- 1+ data layer UIs (OpenSearch Dashboards, ClickHouse Operator)

**Services running:**
- Qdrant vector database (data)
- OpenSearch cluster (data)
- System infrastructure (Karpenter, AWS controllers)

**Cost impact:** $35.80/day savings ($1,074/month, $13,049/year)

**Node reduction:** 5-7 nodes → 1-2 nodes (Karpenter consolidates to minimum)

**Use case:**
```bash
./scale-dev.sh down full    # Full shutdown for cost savings
# ... application is OFFLINE ...
./scale-dev.sh up full      # Restore everything
```

---

## 🚀 Usage Guide

### 1. **Preview before scaling**

```bash
# See what would change with dry-run
./scale-dev.sh dry-run down full

# Expected output:
#   DRY: dev/rfpb-platform-apps-api: 1→0 replicas | cost: $2.00→$0.00/day
#   DRY: dev/rfpb-platform-apps-extraction: 1→0 replicas | cost: $2.00→$0.00/day
#   ...
#   DRY-RUN: Would scale 30 services, impact: $35.80/day
```

### 2. **Check current status**

```bash
./scale-dev.sh status

# Shows:
#   - Current replica counts per deployment
#   - Ready pod counts
#   - Daily/monthly/annual cost
#   - Active node count
```

### 3. **Estimate profile cost**

```bash
./scale-dev.sh cost full

# Output:
#   Profile total: $35.80/day
#   Monthly savings: $1,074/month
#   Annual savings: $13,049/year
```

### 4. **Scale down (save money)**

```bash
# Full scale-down
./scale-dev.sh down full

# Or just app + monitoring
./scale-dev.sh down medium

# Or just apps
./scale-dev.sh down light
```

### 5. **Scale up (restore service)**

```bash
# Restore with same profile used for scale-down
./scale-dev.sh up full

# Or restore just apps
./scale-dev.sh up light
```

### 6. **Health check**

```bash
./scale-dev.sh health

# Shows:
#   - Node status (Running, NotReady, etc.)
#   - Pod status (Running, Pending, Failed counts)
#   - Cluster capacity
```

---

## ⏱️ Timing & Behavior

### Scale-Down Process
1. Identifies services in profile
2. Scales each to 0 replicas (pods terminate)
3. Waits 60 seconds for Karpenter to consolidate
4. Saves state to `~/.scaling-state.json` for audit/recovery

**Time required:** ~90 seconds for full scale-down + Karpenter consolidation

### Scale-Up Process
1. Scales all services to 1 replica
2. Pods pull images from ECR (first time may take 30-60s)
3. Readiness probes verify pod is healthy
4. Service DNS immediately available (kubernetes service discovery)

**Time required:** 60-180 seconds depending on image cache hits

### Data Persistence
- **PVC-backed services** (Qdrant, OpenSearch, Valkey): Data persists across scale-down
- **emptyDir volumes**: Data lost on pod termination (not scaled down)
- **RDS**: Never scaled (AWS managed, always available)

---

## 🔧 Advanced Usage

### List all profiles and services

```bash
./scale-dev.sh list
```

### CronJob automation (optional future)

Example: Scale down every day at 10 PM, up at 6 AM

```bash
# Scale down at 10 PM IST (16:30 UTC)
0 16 * * * /tmp/scaling/scale-dev.sh down full >> /var/log/scale-dev.log 2>&1

# Scale up at 6 AM IST (00:30 UTC)
30 0 * * * /tmp/scaling/scale-dev.sh up full >> /var/log/scale-dev.log 2>&1
```

### Integration with monitoring

State is saved to `~/.scaling-state.json`:

```json
{
  "action": "down",
  "profile": "full",
  "timestamp": "2026-09-19T12:34:56Z",
  "user": "ravish.tiwari",
  "nodes_before": 6
}
```

Alerts can query this file to trigger cost-tracking dashboards.

---

## ⚠️ Important Notes

### What gets scaled down in `full` profile
- **Application layer:** All RFP Builder services go OFFLINE
- **API gateway:** APISIX down (no ingress routing)
- **Monitoring:** Dashboards/logs unavailable
- **Cert renewal:** cert-manager paused (only matters if domain expires during downtime)
- **Secrets sync:** External Secrets controller down (new secrets can't be synced; use before scale-down)

### What stays up
- **Qdrant:** Vector database (persistent, required for app restart)
- **OpenSearch:** Search index (persistent, required for app restart)
- **RDS:** PostgreSQL managed by AWS (never scaled)
- **Karpenter:** Node provisioner (cluster infrastructure)
- **System services:** CoreDNS, EBS CSI, load balancer controller

### Safe to scale down?
✅ **Yes, safe:**
- All 30 services have PVC or no persistent state
- Data layer (Qdrant, OpenSearch) uses PVC so data persists
- Scaling up restores full functionality
- No manual intervention needed post-scale-up

⚠️ **Not safe if:**
- You need real-time ingress routing during downtime
- You're in the middle of a Jenkins CI/CD pipeline
- You need to renew SSL certificates (cert-manager is down)
- You expect external webhook calls (API gateway down)

---

## 📋 Troubleshooting

### Pods stuck in `Pending` after scale-up?

**Cause:** Karpenter node consolidation went too aggressive; not enough capacity

**Fix:**
```bash
# Check node capacity
kubectl top nodes

# Check pod events
kubectl describe pod -n NAMESPACE POD_NAME

# Manual scale-up:
kubectl scale deployment POD_NAME -n NAMESPACE --replicas=0
kubectl scale deployment POD_NAME -n NAMESPACE --replicas=1
```

### Services don't scale back up?

**Cause:** Helm releases might have `enabled=false` in values

**Fix:**
```bash
# Check Terraform variables
cd terraform/projects/services
cat vars/dev.tfvars | grep enable_

# Re-apply if needed
terraform apply -auto-approve
```

### Cost estimates seem wrong?

**Check:** `SERVICE_COST` map in `scale-dev.sh` — update if instance sizes changed

```bash
# View current estimates
./scale-dev.sh cost full
```

---

## 📞 Support & Monitoring

### Log file location
```bash
cat ~/.scaling/scale-dev.log
```

### Manual kubectl override (if script fails)

```bash
# Scale specific deployment
kubectl scale deployment rfpb-platform-apps-api -n dev --replicas=0

# Scale all in namespace
kubectl scale deployment -n dev --all --replicas=0

# Scale statefulsets
kubectl scale statefulset dev-valkey -n dev-data --replicas=0
```

### Verify state saved
```bash
cat ~/.scaling-state.json
```

---

## 🎯 Recommended Workflow

### Development Day (9 AM - 6 PM IST)
```bash
# Morning: Scale up app + monitoring
./scale-dev.sh up medium

# Work...

# Evening: Scale down to save overnight
./scale-dev.sh down full
```

### CI/CD Pipeline
```bash
# Before testing
./scale-dev.sh up full

# Run tests
./scale-dev.sh dry-run down full  # Preview savings
./scale-dev.sh down full           # Save money

# Alert: 6 AM auto-scale-up (via CronJob)
```

### Incident Response
```bash
# Production issue? Restore immediately
./scale-dev.sh up full

# Debug...

# When stable again
./scale-dev.sh down full
```

---

## 📚 Reference

| Command | Time | Cost Saved | Nodes After |
|---|---|---|---|
| `scale-dev.sh up full` | 60-180s | — | 5-7 |
| `scale-dev.sh down full` | 90s | $35.80/day | 1-2 |
| `scale-dev.sh status` | 5s | — | — |
| `scale-dev.sh dry-run down full` | 2s | preview | — |

**Annual Savings Potential (Full Profile):** $13,049

---

**Generated:** 2026-09-19
**Last Updated:** 2026-09-19
**Maintained by:** NeGD MLOps Team
