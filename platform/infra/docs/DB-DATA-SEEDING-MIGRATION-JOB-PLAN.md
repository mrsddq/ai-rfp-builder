# DB Data Seeding & Migration Job Pipeline Plan

**Status:** RFPB-216 Phase 3b—Seeding pipeline (design + execution roadmap)
**Scope:** DataSeedingJobRole (IAM), seeding job (K8s), knowledge base ingestion (RDS+Qdrant+OpenSearch)
**Related:** Platform service deployment (Phase 3a, ✅ completed), Docker image build/push, KB data sync

---

## What This Does

We're building an automated system to populate the knowledge base (KB) across three databases:
- **PostgreSQL (RDS):** Stores rules, metadata, and document structure
- **Qdrant:** Stores vector embeddings for semantic search
- **OpenSearch:** Indexes documents for full-text search

**How it works:**
1. A Kubernetes Job downloads the KB bundle from AWS S3
2. It runs database migrations to set up schema
3. It loads all data into the three databases simultaneously
4. The job completes and stays in history for 24 hours (for troubleshooting)

This is a **one-time seeding job per environment** (dev, uat, prod). Later, we can add a scheduled job for periodic updates (Phase 2).

The job pod gets temporary AWS credentials via Kubernetes Pod Identity, similar to how Gemma model predictor downloads models, or how Jenkins runs infrastructure changes.

---

## How Access Control Works

The seeding job needs to:
- Read KB data from AWS S3
- Write to PostgreSQL, Qdrant, and OpenSearch
- Access database credentials from AWS Secrets Manager

Instead of hardcoding AWS keys (dangerous), we use **Pod Identity**: the Kubernetes cluster automatically gives the pod temporary, short-lived AWS credentials for only what it needs.

```
Seeding Job Pod (in K8s)
    ↓ (via Pod Identity)
DataSeedingJobRole (AWS IAM role, least-privilege)
    ↓ (allows)
├─ S3: Read KB bundle
├─ RDS: Query/write data
├─ Secrets Manager: Fetch DB password
├─ KMS: Decrypt secrets
└─ Qdrant & OpenSearch: Direct (no AWS needed)
```

---

## Implementation Steps

### Step 1: AWS Credentials Role (Already exists)

**File:** `terraform/projects/base-infra/vars/dev.tfvars` (lines 544–671)

The AWS IAM role `DataSeedingJobRole` is ready. It has permissions to:
- ✅ Read KB data from S3 (only `kb-bundle/` folder)
- ✅ Read app storage from S3 (if needed)
- ✅ Access database passwords from Secrets Manager
- ✅ Decrypt encrypted data with KMS
- ❌ Delete anything / modify settings (least-privilege)

### Step 2: Kubernetes Identity Setup (To Create)

**File:** `terraform/projects/services/data-seeding.tf` (new)

Creates a Kubernetes ServiceAccount and links it to the AWS role. This tells the cluster: "When the seeding job runs, give it the DataSeedingJobRole credentials."

Without this link, the pod has no AWS access.

### Step 3: The Seeding Job (To Create)

**File:** `helm/rfpb-platform/templates/job-kb-seeding.yaml` (new)

Creates a Kubernetes Job that:
1. Downloads KB bundle from S3
2. Runs database migrations (creates tables)
3. Inserts data into PostgreSQL, Qdrant, OpenSearch
4. Completes and stays in history for 24 hours (for debugging)
5. Auto-cleans up after 24h

---

## Execution Roadmap (High-Level)

| Phase | Step | Env | Owner | Status |
|-------|------|-----|-------|--------|
| **Pre-req** | Verify Ollama CPU deployment in dev-ai-inference | dev | Infra | ✅ Done |
| **Pre-req** | Upload KB bundle to S3 (mum-s3-mlops-rfp-builder-dev/kb-bundle) | dev | Infra | ⏳ Ready |
| **1** | Create ServiceAccount + Pod Identity in services project | dev | Infra | ⏳ Ready |
| **2** | Deploy KB seeding Job to ingestion namespace | dev | Infra | ⏳ Ready |
| **3** | Verify data in RDS, Qdrant, OpenSearch | dev | Infra+Platform | ⏳ Ready |
| **4** | Test platform services (api, extraction, retrieval) with seeded data | dev | Platform | ⏳ Ready |
| **5** | Extend to UAT/Prod environments (per-env IAM + S3 buckets) | uat, prod | Infra | 🔴 Later |
| **6** | Add periodic sync CronJob (Phase 2 deferral) | All | Infra | 🔴 Later |

---

## Phase-by-Phase Tasks

### Phase 1: IAM & ServiceAccount Setup

- [x] DataSeedingJobRole defined in base-infra (dev.tfvars, lines 544–671)
- [ ] Create ServiceAccount + Pod Identity in `terraform/projects/services/data-seeding.tf`
  - ServiceAccount: `data-seeding-job` (namespace: `ingestion`)
  - EKS Pod Identity association → DataSeedingJobRole
- [ ] Add Helm Job template in platform chart
  - Job: `kb-seeding-job` (pulls from S3, runs migrations, seeds data)
  - ConfigMap: Seeding config (S3 path, DB pool, Qdrant/OpenSearch endpoints)

### Phase 2: Job Deployment & Verification (dev)

- [ ] Upload KB bundle to S3 (prefix: `kb-bundle/latest/`)
- [ ] Deploy seeding Job via Helm release (or direct kubectl apply)
- [ ] Verify Pod Identity credentials injected (`env | grep AWS`)
- [ ] Monitor Job logs: alembic migrations, S3 downloads, data writes
- [ ] Verify RDS: data in rulebooks/migrations tables
- [ ] Verify Qdrant: vector collections created, records ingested
- [ ] Verify OpenSearch: indices created, documents indexed
- [ ] Clean up Job history (TTL after 24h)

### Phase 3: Platform Service Validation

- [ ] Test retrieval service with seeded vectors
- [ ] Test extraction service with seeded rules
- [ ] Test api service with seeded KB data
- [ ] Verify no cross-namespace leakage (seeding job only in `ingestion` ns)

### Phase 4: Multi-Environment Extension (UAT/Prod)

- [ ] Extend DataSeedingJobRole for UAT/Prod (S3 buckets, Secrets Manager)
- [ ] Deploy seeding Job per environment (per-env S3 paths, RDS endpoints)
- [ ] Verify each env's data isolation (no prod data in dev)

### Phase 5: Operational Readiness (Phase 2 deferral)

- [ ] Add CronJob for periodic KB sync (scheduled, not one-shot)
- [ ] CloudWatch Logs + alarms for Job failures
- [ ] Runbook: Recovery if seeding fails mid-ingestion

---

## Environments & Scaling

| Env | IAM Role ARN | Namespace | S3 Bucket | RDS Endpoint |
|-----|---|---|---|---|
| **dev** | `arn:aws:iam::000000000000:role/DataSeedingJobRole` | `ingestion` | `mum-s3-mlops-rfp-builder-dev` | `postgres.data.svc.cluster.local` |
| **uat** | Same | Same | `mum-s3-mlops-rfp-builder-uat` | uat RDS endpoint |
| **prod** | Same account, region | Same | `mum-s3-mlops-rfp-builder-prod` | prod RDS endpoint |
| **dr** | `arn:aws:iam::000000000000:role/DataSeedingJobRole` (ap-south-2) | Same | `mum-s3-mlops-rfp-builder-dr` | dr RDS endpoint |

---

## Files to Create

```
terraform/projects/
├── services/
│   └── data-seeding.tf          (ServiceAccount + Pod Identity)

helm/rfpb-platform/
├── templates/
│   ├── job-kb-seeding.yaml      (one-shot KB ingestion job)
│   └── configmap-data-seeding.yaml (Config: S3 paths, timeouts)

scripts/ (in negd-rfpb-platform)
├── seed_knowledge_base.py       (main ingestion script)
└── seed_vectors.py              (optional: vector sync)
```

---

## Success Criteria

- [ ] Pod assumes DataSeedingJobRole credentials via EKS Pod Identity
- [ ] Job downloads KB bundle from S3 without errors
- [ ] RDS migrations run (alembic) without failures
- [ ] Qdrant receives vector embeddings and acknowledges writes
- [ ] OpenSearch receives documents and creates indexes
- [ ] Job completes within 10 minutes (SLA)
- [ ] Job history preserved 24h (TTL), then cleaned up
- [ ] Logs accessible via CloudWatch or Loki
- [ ] Multiple environments (dev/uat/prod/dr) all work without cross-contamination

---

## Dependencies & Blockers

**✅ Completed (RFPB-216 Phase 3a):**
- DataSeedingJobRole defined in base-infra IAM layer
- Platform services deployed (api, extraction, retrieval, web)
- Ollama CPU running in dev-ai-inference
- Qdrant + OpenSearch running in dev-data namespace
- ExternalSecrets operator for credential injection

**⏳ Ready to start:**
- ServiceAccount + Pod Identity (terraform/projects/services/data-seeding.tf)
- KB Seeding Job Helm template
- KB bundle upload to S3

**🔴 Not ready:**
- Per-env IAM extensions for UAT/Prod (Phase 4)
- CronJob variant (Phase 5)

---

## Related Tickets & Docs

- **RFPB-216 Phase 3a:** Platform deployment (api, extraction, retrieval, web) — ✅ done
- **RFPB-185:** Base infrastructure (EKS, Karpenter, operators) — ✅ done
- **Base-infra IAM:** `terraform/projects/base-infra/vars/dev.tfvars` (DataSeedingJobRole, lines 544–671)
- **Platform Helm chart:** `helm/rfpb-platform/` (shared single source of truth)
