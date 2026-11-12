# KB Bundle RDS Migration Job — Handoff

**Ticket:** RFPB-216 Phase 3b
**Status:** RDS migration job deployed and running
**Date:** 2026-09-25

---

## What Was Completed

### 1. ✅ DataSeedingJobRole IAM Role
- **Created in AWS:** `DataSeedingJobRole` with permissions for:
  - S3: Read KB bundles from `s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/*`
  - Secrets Manager: Read RDS credentials
  - KMS: Decrypt operations
- **Location:** `terraform/projects/base-infra/vars/dev.tfvars` (data-seeding block)
- **Applied:** Yes, role exists in AWS account 000000000000

### 2. ✅ Pod Identity Association
- **Resource:** `aws_eks_pod_identity_association.rfpb_platform_kb_bundle`
- **Location:** `terraform/projects/services/pod-identity-rfpb-platform.tf`
- **Applied:** Yes, association deployed to services project
- **What it does:** Allows rfpb-platform ServiceAccount in dev namespace to assume DataSeedingJobRole

### 3. ✅ Missing Variable Added
- **Variable:** `kb_bundle_role_arn`
- **Location:** `terraform/projects/services/variables.tf`
- **Value (dev):** `arn:aws:iam::000000000000:role/DataSeedingJobRole`
- **Purpose:** Pod Identity annotation on ServiceAccount

### 4. ✅ RDS Migration Job Manifest
- **File:** `../../k8s/jobs/rds-migration-job.yaml`
- **What it does:**
  - Init container: Downloads KB bundle from S3 using aws-cli
  - Main container: Extracts ZIP, runs kb_bundle.py import to seed RDS, Qdrant, OpenSearch
- **Deployed:** Job created and running (kb-rds-migration-dev-20260925011227)

---

## How It Works

```
Job Start
  ↓
[Init Container: download-kb]
  ├─ Auth: Pod Identity (IRSA) ← DataSeedingJobRole
  ├─ Action: aws s3 sync s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/ /tmp/kb-migration/
  └─ Downloads: MANIFEST.json, SHA256SUMS, qdrant/, opensearch/, negd-rfpb-data.zip, kb_bundle.py
  ↓
[Main Container: rds-migration]
  ├─ Extract: python -m zipfile -e negd-rfpb-data.zip /tmp/kb-data
  ├─ Import: python3 kb_bundle.py import \
  │   --bundle /tmp/kb-migration \
  │   --qdrant-url http://qdrant.dev-data.svc.cluster.local:6333 \
  │   --opensearch-url http://opensearch.dev-search.svc.cluster.local:9200 \
  │   --ollama-url http://ollama-cpu.dev-ai-inference.svc.cluster.local:11434 \
  │   --data-dir /tmp/kb-data
  └─ Result: KB data seeded into RDS, Qdrant, OpenSearch
```

---

## KB Bundle Contents

**Source:** `s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/`

- `MANIFEST.json` — Export metadata + counts for verification
- `SHA256SUMS` — Integrity checksums for all files
- `qdrant/provisions.snapshot` — Qdrant vector DB snapshot (76 MB)
- `opensearch/rulebook.index.json` — OpenSearch index definition
- `opensearch/rulebook.ndjson.gz` — OpenSearch documents (1.9 MB)
- `negd-rfpb-data.zip` — KB data (raw, extracted, precedents, corpus) (50 MB)
- `migrations/upgrade-to-head.sql` — Database schema (reference only, kb_bundle.py applies it)
- `kb_bundle.py` — Seeding script (standard library only, Python 3.9+)
- `kb-e9715442c5d9/` — KB-specific files (migrations folder, kb_bundle.py copy)

---

## Status of Current Job Run

**Job Name:** `kb-rds-migration-dev-20260925011227`
**Started:** 2026-09-25 01:12:27 UTC
**Status:** Running (as of 01:14)

### To Monitor:

```bash
# Check job status
kubectl -n dev get job kb-rds-migration-dev-20260925011227

# View logs (real-time)
kubectl -n dev logs -l batch.kubernetes.io/job-name=kb-rds-migration-dev-20260925011227 -f

# Check pod status
kubectl -n dev get pods -l batch.kubernetes.io/job-name=kb-rds-migration-dev-20260925011227
```

### Expected Duration:
- Init container (S3 download): ~30-60 seconds (50 MB over network)
- ZIP extraction: ~10-20 seconds (50 MB unzip)
- KB import (qdrant + opensearch + RDS): ~2-5 minutes (depending on network/DB latency)
- **Total:** 3-7 minutes

---

## Files Modified

### Terraform
- `terraform/projects/base-infra/vars/dev.tfvars` — DataSeedingJobRole added
- `terraform/projects/services/variables.tf` — kb_bundle_role_arn variable added
- `terraform/projects/services/vars/dev.tfvars` — kb_bundle_role_arn value set
- `terraform/projects/services/pod-identity-rfpb-platform.tf` — Pod Identity association created

### Kubernetes
- `../../k8s/jobs/rds-migration-job.yaml` — Job manifest for KB seeding

---

## Commits

```
5d8f948  Fix RDS migration job KB bundle path and add missing kb_bundle_role_arn variable
...
<additional commits for iterative fixes>
```

---

## Known Limitations & Next Steps

| Item | Status | Notes |
|------|--------|-------|
| KB bundle download (S3) | ✅ Working | Init container with IRSA handles auth |
| ZIP extraction | ✅ Working | Using python -m zipfile (no unzip CLI needed) |
| kb_bundle.py import | ⏳ Testing | Running now, verify when job completes |
| RDS data seeding | ⏳ Testing | Via kb_bundle.py, no separate SQL needed |
| Qdrant snapshot restore | ⏳ Testing | kb_bundle.py handles snapshot restoration |
| OpenSearch index restore | ⏳ Testing | kb_bundle.py handles NDJSON restoration |

---

## Troubleshooting

### Pod Authorization Fails (AccessDenied)
- Check Pod Identity association: `aws eks describe-pod-identity-association --cluster-name mum-k8s-rfp-builder-dev`
- Verify DataSeedingJobRole exists: `aws iam get-role --role-name DataSeedingJobRole`
- Verify ServiceAccount annotation: `kubectl -n dev get sa rfpb-platform -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'`

### S3 Download Fails (404)
- Verify bucket and path: `aws s3 ls s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/`
- Check file permissions and bucket policy
- Confirm IRSA has s3:GetObject and s3:ListBucket on the bucket

### ZIP Extraction Fails
- Check zip file integrity: `aws s3 ls s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/negd-rfpb-data.zip`
- Verify file was downloaded: check job logs for "Completed X MiB"

### kb_bundle.py Import Fails
- Check bundle validity: `python3 kb_bundle.py verify --bundle /tmp/kb-migration`
- Verify target services reachable: curl Qdrant, OpenSearch, check DNS
- Check kb_bundle.py logs for specific errors (database, vector DB, search engine)

---

## Resume Work

If the job fails:

1. **Check logs:**
   ```bash
   kubectl -n dev logs kb-rds-migration-dev-20260925011227 --tail=100
   ```

2. **Fix the issue** (likely network/permission related)

3. **Re-run the job:**
   ```bash
   kubectl -n dev delete job kb-rds-migration-dev-20260925011227
   cd /path/to/worktree
   TIMESTAMP=$(date +%Y%m%d%H%M%S)
   JOB_NAME="kb-rds-migration-dev-$TIMESTAMP"
   sed "s/kb-rds-migration-dev-{{ now | date \"20060102150405\" }}/$JOB_NAME/" ../../k8s/jobs/rds-migration-job.yaml | \
     kubectl apply -f -
   ```

---

## Verification Checklist

Once the job completes successfully:

- [ ] Job status: `kubectl -n dev get job kb-rds-migration-dev-* --sort-by=.metadata.creationTimestamp | tail -1` shows `1/1`
- [ ] RDS data seeded: Connect to RDS and verify tables exist (rulebooks, metadata, document_structure)
- [ ] Qdrant collections: `curl http://qdrant.dev-data.svc.cluster.local:6333/collections` returns corpus collection
- [ ] OpenSearch indices: `curl http://opensearch.dev-search.svc.cluster.local:9200/_cat/indices` shows rulebook index
- [ ] API can load KB: Deploy API pod and verify KB environment variables are set

---

## Next Phase

**Phase 3c:** API deployment with KB initialization
**When ready:** Merge this worktree back to main, create PR for review

Co-Authored-By: Claude Code <owner@example.com>
