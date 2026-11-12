# RDS Migration Job — Handoff (Morning Retry)

**Ticket:** RFPB-216 Phase 3b
**Status:** Infrastructure ready, job needs retry
**Date:** 2026-09-25
**Resume:** 2026-09-25 morning

---

## What Was Completed

### ✅ Infrastructure (All Applied)

1. **DataSeedingJobRole IAM**
   - Created in AWS: `arn:aws:iam::000000000000:role/DataSeedingJobRole`
   - Permissions: S3 read (kb-bundle), Secrets Manager read, KMS decrypt
   - Location: `terraform/projects/base-infra/vars/dev.tfvars`
   - Status: Applied and verified in AWS

2. **Pod Identity Association**
   - Resource: `aws_eks_pod_identity_association.rfpb_platform_kb_bundle`
   - Location: `terraform/projects/services/pod-identity-rfpb-platform.tf`
   - Variable added: `terraform/projects/services/variables.tf` (kb_bundle_role_arn)
   - Value: `arn:aws:iam::000000000000:role/DataSeedingJobRole`
   - Status: Applied to services project

3. **RDS Migration Job Manifest**
   - File: `../../k8s/jobs/rds-migration-job.yaml`
   - Design: Init container (S3 download) + main container (kb_bundle.py import)
   - Status: Created, running, needs retry with fixed S3 sync

### Latest Issue Fixed
**Problem:** Checksum validation failed on `migrations/upgrade-to-head.sql`
- Root cause: Both `/migrations/upgrade-to-head.sql` (root level) and `/kb-e9715442c5d9/migrations/upgrade-to-head.sql` (nested) were being synced
- Files had different timestamps, causing SHA256 mismatch
- Solution: Exclude nested `kb-e9715442c5d9/*` folder entirely

**Commit:** Exclude nested kb-e9715442c5d9 folder to avoid checksum conflicts

---

## Job Manifest Details

```yaml
Job: kb-rds-migration-dev-<TIMESTAMP>
Namespace: dev
ServiceAccount: rfpb-platform (has Pod Identity → DataSeedingJobRole)

Init Container: download-kb
  Image: amazon/aws-cli:latest
  Action: aws s3 sync s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/ /tmp/kb-migration/
  Excludes: .DS_Store, kb-c6663dbc4f4f/*, kb-e9715442c5d9/*
  Auth: Pod Identity (IRSA) — automatic AWS credential injection
  Downloads: ~50 MB total (3-5 minutes typically)
    - MANIFEST.json, SHA256SUMS (validation)
    - qdrant/provisions.snapshot (76 MB)
    - opensearch/*.json, *.ndjson.gz (1.9 MB)
    - negd-rfpb-data.zip (50 MB KB data)
    - kb_bundle.py (seeding script)
    - migrations/upgrade-to-head.sql

Main Container: rds-migration
  Image: 000000000000.dkr.ecr.ap-south-1.amazonaws.com/mum-ecr-ingestion-rfp-builder-dev:7a2dac5
  Actions:
    1. Extract: python -m zipfile -e /tmp/kb-migration/negd-rfpb-data.zip /tmp/kb-data
    2. Import: python3 /tmp/kb-migration/kb_bundle.py import \
         --bundle /tmp/kb-migration \
         --qdrant-url http://qdrant.dev-data.svc.cluster.local:6333 \
         --opensearch-url http://opensearch.dev-search.svc.cluster.local:9200 \
         --ollama-url http://ollama-cpu.dev-ai-inference.svc.cluster.local:11434 \
         --data-dir /tmp/kb-data
  Expected duration: 2-7 minutes total
```

---

## How to Resume (Morning)

### 1. Check Previous Job Status
```bash
kubectl -n dev get job -l component=rds-migration --sort-by=.metadata.creationTimestamp | tail -5
```

### 2. Clean Up Failed Jobs
```bash
kubectl -n dev delete jobs -l component=rds-migration
```

### 3. Create New Job
```bash
cd /Users/ravish.tiwari/Projects/labsindia/meity/rfp-builder/negd-rfpb-mlops-infra/.claude/worktrees/feature+RFPB-196-gemma4-kserve

TIMESTAMP=$(date +%Y%m%d%H%M%S)
JOB_NAME="kb-rds-migration-dev-$TIMESTAMP"
sed "s/kb-rds-migration-dev-{{ now | date \"20060102150405\" }}/$JOB_NAME/" ../../k8s/jobs/rds-migration-job.yaml | \
  kubectl apply -f -

echo "Job created: $JOB_NAME"
```

### 4. Monitor
```bash
# Watch job status
kubectl -n dev get job $JOB_NAME -w

# Check logs in real-time
kubectl -n dev logs -l batch.kubernetes.io/job-name=$JOB_NAME -f

# Check pod status
kubectl -n dev get pods -l batch.kubernetes.io/job-name=$JOB_NAME -w
```

### 5. Verify Success
Job shows `1/1` completions, logs end with:
```
✅ KB import completed
✅ KB seeding job completed
```

---

## Expected Success Indicators

Once job completes:

1. **Job Status**
   ```bash
   kubectl -n dev get job kb-rds-migration-dev-* --sort-by=.metadata.creationTimestamp | tail -1
   # Should show: 1/1 in COMPLETIONS
   ```

2. **Logs End With**
   ```
   📥 Importing KB bundle...
   ✅ KB import completed
   ✅ KB seeding job completed
   ```

3. **RDS Data** (verify once deployed)
   ```bash
   psql "$DATABASE_URL" -c "SELECT COUNT(*) FROM rulebooks;"
   ```

4. **Qdrant Collections**
   ```bash
   curl http://qdrant.dev-data.svc.cluster.local:6333/collections
   # Should return corpus collection
   ```

5. **OpenSearch Indices**
   ```bash
   curl http://opensearch.dev-search.svc.cluster.local:9200/_cat/indices
   # Should show rulebook index
   ```

---

## If Job Fails Again

### Common Issues & Fixes

| Error | Cause | Fix |
|-------|-------|-----|
| `AccessDenied` S3 | Pod Identity not working | Verify: `kubectl -n dev get sa rfpb-platform -o yaml \| grep role-arn` |
| Checksum mismatch | Duplicate files in bundle | Confirm excludes in job manifest: `kb-e9715442c5d9/*, kb-c6663dbc4f4f/*` |
| `python: No module` | Missing zipfile | Use `python -m zipfile -e` (standard library) |
| `Connection refused` | Service not ready | Check: `kubectl -n dev-data get pods`, `kubectl -n dev-search get pods` |
| Timeout (>7 min) | Network/DB latency | Check pod resources, network connectivity, DB/cache status |

### Debug Steps
```bash
# Enter pod for debugging
kubectl -n dev run -it debug --image=amazon/aws-cli:latest --restart=Never -- /bin/bash

# Inside pod:
aws sts get-caller-identity  # Verify IRSA auth
aws s3 ls s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/  # Verify S3 access
curl http://qdrant.dev-data.svc.cluster.local:6333/health  # Verify services
```

---

## Git Commits (This Session)

```
3d54df2  Include all KB bundle files, fix trailing whitespace
<hash>   Exclude nested kb-e9715442c5d9 folder to avoid checksum conflicts
...
(earlier fixes for S3 path, variable declarations, manifest refinements)
```

---

## Files in This Worktree

- `../../k8s/jobs/rds-migration-job.yaml` — K8s Job manifest (ready to deploy)
- `terraform/projects/services/pod-identity-rfpb-platform.tf` — Pod Identity Terraform
- `terraform/projects/services/variables.tf` — Added kb_bundle_role_arn variable
- `terraform/projects/services/vars/dev.tfvars` — Set role ARN value
- `terraform/projects/base-infra/vars/dev.tfvars` — DataSeedingJobRole definition
- `KB-BUNDLE-HANDOFF.md` — Detailed reference docs

---

## Next Phase

**After successful RDS migration:**
1. Verify KB data in RDS, Qdrant, OpenSearch
2. Deploy API with KB init container (existing Phase 3a work)
3. Test API KB loading
4. Merge worktree to main, create PR
5. Move to Phase 3c (platform deployment)

---

**Ready to retry:** Just run the job creation steps above in the morning.
**Expected time:** 5-10 minutes for full completion and verification.

Co-Authored-By: Claude Code <owner@example.com>
