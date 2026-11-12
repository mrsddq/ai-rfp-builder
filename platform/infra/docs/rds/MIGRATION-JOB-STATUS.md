# RDS Migration Job Status — KB Bundle Ingestion

**Status:** Work in progress (KB bundle S3 download + RDS seeding)
**Target:** Seed knowledge base data into RDS, Qdrant, OpenSearch for dev environment

---

## What Was Completed

### 1. ✅ KB Bundle Init Container for API
- Init container downloads KB bundle from S3 at pod startup
- API deployment updated with KB environment variables
- Terraform + Helm configuration ready
- **Files:** `helm/rfpb-platform/templates/api-deployment.yaml`, Terraform helm sets

### 2. ✅ RDS Migration Job Manifest
- Kubernetes Job created that:
  - Downloads KB bundle from S3 (init container)
  - Runs database migrations (alembic)
  - Seeds data into RDS, Qdrant, OpenSearch (main container)
- **File:** `../../k8s/jobs/rds-migration-job.yaml` (ready for deployment)

### 3. ✅ Pod Identity (IRSA) Terraform Configuration
- Created `terraform/projects/services/pod-identity-rfpb-platform.tf`
- Associates rfpb-platform ServiceAccount with DataSeedingJobRole
- **Status:** Terraform file created but not yet applied (Makefile worktree limitation)

---

## What's Blocking Deployment

### Issue #1: Pod Identity Association Not Active

**Symptom:** Job init container fails with:
```
fatal error: An error occurred (AccessDenied) when calling the
AssumeRoleWithWebIdentity operation: Not authorized to perform
sts:AssumeRoleWithWebIdentity
```

**Root Cause:** The `aws_eks_pod_identity_association` Terraform resource hasn't been applied yet because:
- The resource is in a worktree-specific Terraform file
- The Makefile runs Terraform from the parent directory
- Variables and resources from the worktree aren't visible to parent Terraform

**Solution Required:** Apply Pod Identity association (one of):
1. **Option A (Manual):**
   ```bash
   aws eks create-pod-identity-association \
     --cluster-name <cluster-name> \
     --namespace dev \
     --service-account rfpb-platform \
     --role-arn "arn:aws:iam::000000000000:role/DataSeedingJobRole"
   ```

2. **Option B (Terraform from worktree):**
   ```bash
   cd /Users/ravish.tiwari/Projects/labsindia/meity/rfp-builder/negd-rfpb-mlops-infra/.claude/worktrees/feature+RFPB-196-gemma4-kserve/terraform/projects/services
   AWS_PROFILE=negd-iam terraform apply -var-file=./vars/base.tfvars -var-file=./vars/dev.tfvars
   ```

3. **Option C (Merge worktree changes upstream):**
   - Merge worktree Terraform files into main mlops-infra repo
   - Re-run Makefile from main repo

---

## Current Job Status

**Latest job:** `kb-rds-migration-dev-20260925001455` (Failed due to IRSA issue)

```
Status:      Failed
Reason:      Init container failed (S3 access denied)
Completions: 0/1
```

**To verify once IRSA is fixed:**
```bash
# Clean up failed job
kubectl -n dev delete job kb-rds-migration-dev-*

# Create new job
cd /Users/ravish.tiwari/Projects/labsindia/meity/rfp-builder/negd-rfpb-mlops-infra/.claude/worktrees/feature+RFPB-196-gemma4-kserve
TIMESTAMP=$(date +%Y%m%d%H%M%S)
JOB_NAME="kb-rds-migration-dev-$TIMESTAMP"
sed "s/kb-rds-migration-dev-{{ now | date \"20060102150405\" }}/$JOB_NAME/" ../../k8s/jobs/rds-migration-job.yaml | \
kubectl apply -f -

# Monitor
kubectl -n dev get job $JOB_NAME -w
kubectl -n dev logs -l batch.kubernetes.io/job-name=$JOB_NAME -c download-kb-bundle -f
```

---

## KB Bundle Details

**Source S3 location:**
```
s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/kb-e9715442c5d9/kb-bundle.zip
```

**Contents (expected after extraction):**
```
/srv/kb/
├── corpus/
│   └── corpus_index.csv         # Full-text search index
├── precedents/                  # Case law examples
├── extracted/
│   └── RELEASE.json             # Release metadata
└── raw/                         # Audit/source data
```

**Destination (RDS):**
- Database: `rfpb` (postgres.data.svc.cluster.local:5432)
- Tables: rulebooks, metadata, document_structure (created by alembic migrations)

**Vector DB (Qdrant):**
- URL: `http://qdrant.dev-data.svc.cluster.local:6333`
- Collections: corpus_embeddings (BGE-M3 vectors)

**Search (OpenSearch):**
- URL: `http://opensearch.dev-search.svc.cluster.local:9200`
- Indices: corpus_full_text

---

## Files for Implementation

### Committed (Ready)
- ✅ `../../k8s/jobs/rds-migration-job.yaml` — One-off Kubernetes Job manifest
- ✅ `terraform/projects/services/pod-identity-rfpb-platform.tf` — IRSA configuration
- ✅ `terraform/projects/services/variables.tf` — kb_bundle_role_arn variable
- ✅ `terraform/projects/services/vars/dev.tfvars` — kb_bundle_role_arn value

### Pending (Need to Apply)
- ⏳ Pod Identity association (manual or Terraform)
- ⏳ Restart migration job after IRSA is active

---

## Next Steps

1. **Fix Pod Identity Association:**
   - Run Terraform apply from worktree OR
   - Create association manually via AWS CLI

2. **Verify ServiceAccount has IRSA:**
   ```bash
   kubectl -n dev get sa rfpb-platform -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
   # Should output: arn:aws:iam::000000000000:role/DataSeedingJobRole
   ```

3. **Re-run migration job:**
   - Delete old job
   - Create new job (should succeed now)
   - Monitor logs

4. **Verify data seeded:**
   ```bash
   # RDS
   psql postgres://user:owner@example.com/rfpb -c "SELECT COUNT(*) FROM rulebooks;"

   # Qdrant
   curl http://qdrant.dev-data.svc.cluster.local:6333/collections

   # OpenSearch
   curl http://opensearch.dev-search.svc.cluster.local:9200/_cat/indices
   ```

---

## References

- **KB Bundle Plan:** `DB-DATA-SEEDING-MIGRATION-JOB-PLAN.md` (full design)
- **API Deployment:** `../architecture/KB-INIT-CONTAINER.md` (API init container)
- **Deploy Guide:** `../runbooks/DEPLOY-KB-BUNDLE.md` (API deployment procedure)
- **Job Manifest:** `../../k8s/jobs/rds-migration-job.yaml` (this job)
- **Pod Identity TF:** `terraform/projects/services/pod-identity-rfpb-platform.tf` (IRSA config)
