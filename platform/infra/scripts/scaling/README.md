# Cost Optimization — Kubernetes Scaling Scripts

**Purpose:** Automated cost management for NeGD RFP Builder dev environment by scaling non-essential services up/down on demand.

**Status:** Active — used daily for dev cost optimization

**Annual Savings:** $13,049 (full profile)

---

## 📁 Contents

| File | Purpose |
|------|---------|
| `scale-dev.sh` | Main scaling orchestrator (executable) |
| `SCALING-GUIDE.md` | Complete usage guide, profiles, troubleshooting |
| `README.md` | This file |

---

## 🚀 Quick Start

### Install

```bash
# Already in project repo? Files are in scripts/scaling/
cd scripts/scaling

# Make executable
chmod +x scale-dev.sh

# Verify
./scale-dev.sh list
```

### Usage

```bash
# Scale down (save money)
./scale-dev.sh down medium

# Scale up (restore service)
./scale-dev.sh up medium

# Check status
./scale-dev.sh status

# Preview changes
./scale-dev.sh dry-run down full

# Estimate cost
./scale-dev.sh cost full
```

---

## 📊 Scaling Profiles

### `light` Profile
- **Services:** 4 RFP platform apps only
- **Daily Savings:** $8.00
- **Annual:** $2,920
- **Use Case:** Local development, feature testing
- **Downtime:** Apps offline, data persists

```bash
./scale-dev.sh down light   # Stop apps, keep databases
./scale-dev.sh up light     # Restore apps only
```

### `medium` Profile
- **Services:** App layer + monitoring
- **Daily Savings:** $20.00
- **Annual:** $7,300
- **Use Case:** Testing with observability
- **Downtime:** Apps + observability offline

```bash
./scale-dev.sh down medium
./scale-dev.sh up medium
```

### `full` Profile
- **Services:** 32 services (max optimization)
- **Daily Savings:** $35.80
- **Annual:** $13,049
- **Use Case:** Overnight shutdown, cost savings
- **Downtime:** Everything except data layer

```bash
./scale-dev.sh down full    # Full shutdown
./scale-dev.sh up full      # Restore everything
```

---

## ⏱️ Execution Times

| Operation | Duration | Notes |
|-----------|----------|-------|
| Scale down (medium) | ~90 seconds | Includes Karpenter consolidation |
| Scale up (medium) | 60-180 seconds | Depends on image cache hits |
| Dry-run | <2 seconds | Preview only, no changes |
| Status check | 5-10 seconds | Queries all namespaces |

---

## 📝 Services by Profile

### `medium` Profile Breakdown

**Scaled Down (18 services):**

| Namespace | Services |
|-----------|----------|
| `dev` | rfpb-platform-apps-api, -extraction, -retrieval, -web |
| `dev-monitoring` | grafana, loki-gateway, loki-read, otel-collector, sloth, kube-prometheus-stack-kube-state-metrics, -operator, prometheus, alertmanager, tempo, kube-prometheus-stack-grafana, loki-backend, -chunks-cache, -results-cache |

**Kept Running:**
- Qdrant (vector database) — data persistence
- OpenSearch (search engine) — data persistence
- Valkey (cache) — data persistence
- System infrastructure (Karpenter, AWS controllers)

---

## 🔧 Advanced Usage

### Dry-run (preview before executing)

```bash
./scale-dev.sh dry-run down medium
./scale-dev.sh dry-run up full
```

### Cost estimation

```bash
./scale-dev.sh cost light
./scale-dev.sh cost medium
./scale-dev.sh cost full
```

### Cluster health check

```bash
./scale-dev.sh health
```

### View all profiles

```bash
./scale-dev.sh list
```

### Current status

```bash
./scale-dev.sh status
```

---

## 📊 State Tracking

**State saved to:** `~/.scaling-state.json`

```json
{
  "action": "down",
  "profile": "medium",
  "timestamp": "2026-09-19T17:30:00Z",
  "user": "ravish.tiwari",
  "nodes_before": 6
}
```

**Logs saved to:** `~/.scaling/scale-dev.log`

---

## ⚠️ Important Notes

### What Gets Scaled Down in `medium`?

✅ **Scaled to 0:**
- 4 RFP platform app services (API becomes unavailable)
- 14 monitoring/observability services (no dashboards/logs)

✅ **Stays Running:**
- Qdrant (vector DB, persistent)
- OpenSearch (search, persistent)
- Valkey (cache, persistent)
- RDS PostgreSQL (AWS managed, never scaled)
- System infrastructure (Karpenter, EBS CSI, CoreDNS, ALB controller)

### Data Safety

- ✅ **PVC-backed services:** Data persists across scale-down (Qdrant, OpenSearch)
- ✅ **RDS:** Always available (AWS managed)
- ⚠️ **emptyDir volumes:** Data lost if pod terminates (not scaled in this script)
- ✅ **ConfigMaps/Secrets:** Persist via Kubernetes API

### Safe to Scale Down?

**YES** — all services in these profiles have:
- No local state or local state is backed by PVC
- Data layer (databases) stays running
- Full restore available via scale-up
- No manual intervention needed post-scale-up

**NOT safe during:**
- Active CI/CD pipeline (Jenkins may be scaling)
- SSL certificate renewal window (cert-manager down in `full`)
- Incoming webhooks (API gateway down in `full`)

---

## 🎯 Recommended Workflow

### Daily Development

```bash
# Morning: Restore services
./scale-dev.sh up medium

# Work on features...

# Evening: Scale down to save
./scale-dev.sh down medium
```

### Before Scale-Down

```bash
# Always preview first
./scale-dev.sh dry-run down medium

# Check health
./scale-dev.sh health

# Scale down
./scale-dev.sh down medium
```

### After Scale-Up

```bash
# Verify services are healthy
./scale-dev.sh status

# Check if pods are ready
kubectl get pods -A | grep -v Running | grep -v Completed
```

---

## 📋 Troubleshooting

### Pods stuck in `Pending` after scale-up?

```bash
# Check node capacity
kubectl top nodes

# Check pod events
kubectl describe pod -n NAMESPACE POD_NAME

# Manually scale if needed
kubectl scale deployment DEPLOYMENT -n NAMESPACE --replicas=1
```

### Services don't scale back?

```bash
# Check if Terraform has them enabled
grep enable_ terraform/projects/services/vars/dev.tfvars

# If disabled, re-apply
cd terraform/projects/services
terraform apply -auto-approve
```

### Cost estimates differ from actual?

- Update `SERVICE_COST` map in `scale-dev.sh` if instance types changed
- Recalculate based on current EC2 pricing

### Script permission denied?

```bash
chmod +x ./scale-dev.sh
```

---

## 🔐 Security & Compliance

- ✅ **No hardcoded credentials** — Uses kubeconfig + AWS IAM
- ✅ **Audit trail** — State saved to `~/.scaling-state.json`
- ✅ **No data deletion** — Scaling preserves PVC data
- ✅ **Cluster boundaries** — Never touches production
- ✅ **Namespace isolation** — Each namespace scoped independently

---

## 📚 Additional Resources

- **SCALING-GUIDE.md** — Complete guide with examples and advanced usage
- **Kubernetes Docs:** https://kubernetes.io/docs/concepts/workloads/controllers/
- **Karpenter Docs:** https://karpenter.sh/docs/

---

## 👥 Maintenance

**Last Updated:** 2026-09-19

**Maintained by:** NeGD MLOps Team

**Changes tracked in:** Git commits to `scripts/scaling/`

```bash
# View history
git log scripts/scaling/

# Check diff
git diff scripts/scaling/scale-dev.sh
```

---

## 💡 Tips

1. **Always dry-run first:** `./scale-dev.sh dry-run down medium`
2. **Monitor Karpenter:** Watch node consolidation with `kubectl get nodes`
3. **Save on evenings:** Scale down at end-of-day to maximize savings
4. **Test periodically:** Run `./scale-dev.sh up light` weekly to verify functionality
5. **Check logs:** `cat ~/.scaling/scale-dev.log` for audit trail

---

**Ready to save ~$13K/year? Start with:** `./scale-dev.sh down medium`
