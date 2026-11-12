# Deploy API with KB Bundle Init Container

**Status:** RFPB-216 Phase 3b — API deployment with KB data seeding

This guide deploys only the API service with the new KB bundle init container that downloads and unpacks the knowledge base data from S3.

---

## Prerequisites

✅ **Completed (required before proceeding):**
- Platform services deployed (extraction, retrieval, web, ingestion)
- External Secrets Operator running
- Qdrant + OpenSearch live
- Ollama GPU service ready
- KB bundle uploaded to S3: `s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/negd-rfpb-data.zip`

---

## What This Does

**Init container (runs at pod startup):**
1. Uses `amazon/aws-cli:latest` image
2. Downloads KB bundle from S3 using Pod Identity (IRSA)
3. Unpacks to `/srv/kb/` (emptyDir volume)
4. Exits (volume persists for API container)

**API container (main workload):**
1. Mounts `/srv/kb` volume
2. Sets environment variables:
   ```
   CORPUS_INDEX_PATH=/srv/kb/corpus/corpus_index.csv
   PRECEDENTS_PATH=/srv/kb/precedents
   KB_RELEASE_PATH=/srv/kb/extracted/RELEASE.json
   RAW_SOURCE_DIR=/srv/kb/raw
   ```
3. Starts normally; can now load KB data at startup

---

## Deployment Steps

### Step 1: Verify S3 bucket has KB bundle

```bash
# Check S3 bucket exists and has the zip file
aws s3 ls s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/

# Expected output:
# 2026-09-24 14:30:00   1234567890 negd-rfpb-data.zip
```

**If missing:** Upload KB bundle first (see INFRA-DEPLOYMENT-CHECKLIST.md Phase 6, step "Upload KB bundle to S3").

### Step 2: Deploy API only via Terraform

```bash
# In mlops-infra root
make tf-plan PROJECT=services ENV=dev TF_ARGS='-target=helm_release.rfpb_platform_apps_api'

# Review the plan. Should show:
# - Helm release updated (api.image.tag, kbBundle settings, ServiceAccount annotation)
# - No other resources changed

make tf-apply PROJECT=services ENV=dev TF_ARGS='-target=helm_release.rfpb_platform_apps_api'
```

**Expected output:**
```
helm_release.rfpb_platform_apps_api[0]: Modifying...
helm_release.rfpb_platform_apps_api[0]: Modifications complete after 30s.
```

---

## Verification

### Check pod is running and init container completed

```bash
# Watch pod startup
kubectl -n dev-base get pods -l component=api -w

# Expected: Pod goes from Pending → Running
# NAME                                     READY   STATUS    RESTARTS   AGE
# rfpb-platform-apps-api-xxxxx             1/1     Running   0          2m

# Describe pod to see init container success
kubectl -n dev-base describe pod -l component=api

# Look for:
# Init Containers:
#   download-kb-bundle:
#     Container ID:   containerd://...
#     State:          Terminated
#     Reason:         Completed
#     Exit Code:      0
```

### Check init container logs

```bash
# View init container output
kubectl -n dev-base logs -l component=api -c download-kb-bundle

# Expected output:
# Downloading KB bundle from s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/negd-rfpb-data.zip to /srv/kb/
# Extracting negd-rfpb-data.zip...
# KB bundle ready at /srv/kb
# [detailed listing of extracted files]
```

### Verify KB bundle is mounted in API container

```bash
# Exec into API pod
POD=$(kubectl -n dev-base get pods -l component=api -o jsonpath='{.items[0].metadata.name}')

# List KB files
kubectl -n dev-base exec $POD -- ls -lR /srv/kb

# Expected:
# /srv/kb/:
# drwxr-xr-x 3 root root 4096 Sep 24 14:32 corpus
# drwxr-xr-x 3 root root 4096 Sep 24 14:32 precedents
# drwxr-xr-x 3 root root 4096 Sep 24 14:32 extracted
# drwxr-xr-x 3 root root 4096 Sep 24 14:32 raw
```

### Verify environment variables are set

```bash
# Check KB env vars in API container
kubectl -n dev-base exec $POD -- env | grep -E "(CORPUS|PRECEDENTS|KB_RELEASE|RAW_SOURCE)"

# Expected:
# CORPUS_INDEX_PATH=/srv/kb/corpus/corpus_index.csv
# PRECEDENTS_PATH=/srv/kb/precedents
# KB_RELEASE_PATH=/srv/kb/extracted/RELEASE.json
# RAW_SOURCE_DIR=/srv/kb/raw
```

### Test API service is responsive

```bash
# Get API service endpoint
kubectl -n dev-base get svc rfpb-platform-apps-api

# Port-forward to test locally (or curl via ingress)
kubectl -n dev-base port-forward svc/rfpb-platform-apps-api 8080:8080 &

# Test health endpoint
curl http://localhost:8080/health

# Expected: 200 OK + health payload
```

---

## Troubleshooting

### Init container fails: "NoCredentialProviders"

**Cause:** Pod Identity not working — ServiceAccount annotation missing or IAM role not accessible.

**Fix:**
1. Check ServiceAccount annotation exists:
   ```bash
   kubectl -n dev-base get sa rfpb-platform -o jsonpath='{.metadata.annotations.eks\.amazonaws\.com/role-arn}'
   # Should output: arn:aws:iam::000000000000:role/DataSeedingJobRole
   ```

2. Verify EKS Pod Identity association exists:
   ```bash
   aws eks list-pod-identity-associations --cluster-name negd-dev \
     --namespace dev-base --service-account rfpb-platform
   ```

3. If missing, Pod Identity association must be created (in foundation project).

### Init container fails: "S3 access denied" or "bucket not found"

**Cause:** KB bucket doesn't exist or DataSeedingJobRole lacks S3 permissions.

**Fix:**
1. Verify bucket exists:
   ```bash
   aws s3 ls s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/
   ```

2. Check IAM role has S3 permissions (base-infra/vars/dev.tfvars):
   ```bash
   aws iam get-role-policy --role-name DataSeedingJobRole --policy-name s3-read
   # Should include: "s3:GetObject" and "s3:ListBucket" for kb-bundle/
   ```

### Init container fails: "unzip: command not found"

**Cause:** `amazon/aws-cli:latest` image is Alpine Linux; `unzip` not installed by default.

**Fix:** Already addressed in init container script — uses AWS CLI + shell built-ins. If still failing, check image pull was successful.

### API pod never reaches Running

**Cause:** Init container stuck in "Running" (likely S3 download hanging).

**Fix:**
1. Check init container logs for timeout:
   ```bash
   kubectl -n dev-base logs -l component=api -c download-kb-bundle --tail=50
   ```

2. Increase init container timeout (in helm values.yaml):
   ```yaml
   # Not yet implemented; for now, restart pod to retry
   ```

3. Force restart pod:
   ```bash
   kubectl -n dev-base rollout restart deployment rfpb-platform-apps-api
   ```

---

## Rollback (if needed)

Revert to previous API deployment without KB bundle:

```bash
# Undo Terraform changes
git revert --no-commit <commit-hash>  # or manual git reset

# Redeploy
make tf-apply PROJECT=services ENV=dev TF_ARGS='-target=helm_release.rfpb_platform_apps_api'

# Or use Helm directly:
helm upgrade rfpb-platform-apps-api rfpb-platform \
  --namespace dev-base \
  --values <previous-values-file>
```

---

## Success Criteria

- [x] Init container completes successfully (state: Terminated, exit code 0)
- [x] KB bundle files visible in `/srv/kb` inside API pod
- [x] KB environment variables set in API container
- [x] API pod in Running state, ready 1/1
- [x] API service responsive on /health endpoint
- [x] No errors in Pod logs or events

---

## Next Steps

1. **Verify platform services can access KB data:**
   - Test retrieval service with seeded vectors
   - Test extraction service with seeded rules
   - Test api service with KB-aware endpoints

2. **Extend to UAT/Prod environments:**
   - Update `terraform/projects/services/vars/uat.tfvars` with uat bucket + role ARN
   - Update `terraform/projects/services/vars/prod.tfvars` with prod bucket + role ARN
   - Repeat deployment steps for each environment

3. **Add periodic KB sync (Phase 2 deferral):**
   - Create CronJob variant of KB seeding
   - Trigger nightly or on-demand KB updates
   - See RFPB-216-DATA-SEEDING-MIGRATION-JOB-PLAN.md Phase 5 for details
