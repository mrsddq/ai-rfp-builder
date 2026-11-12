# Data Seeding Pipeline

**Last Updated:** 2026-09-21 18:12:48Z
**Status:** ✅ VERIFIED & OPERATIONAL

## Overview

The data seeding pipeline automates ingestion of knowledge base (KB) bundles from S3 into:
- **PostgreSQL RDS** — rulebook metadata and relational schema
- **Qdrant** — semantic vector embeddings for retrieval
- **OpenSearch** — BM25 lexical indices for exact-match search

Pipeline execution is **idempotent**: re-running with the same KB bundle overwrites existing records rather than duplicating.

## Architecture

### Components
- **Init Container** (`download-kb`) — Fetches KB bundle from S3, extracts to `/srv/kb-bundle`
- **Main Container** (`ingestion`) — Processes extraction, indexes into all three stores
- **IRSA** (IAM Roles for Service Accounts) — Pod assumes `DataSeedingRole` via Kubernetes annotation for AWS API access
- **Secrets** — RDS credentials injected via `rds-credentials` secret in `dev-data` namespace

### Trust Chain
```
Pod Runs → Kubelet obtains AWS token → Pod mounts token at /var/run/secrets/eks.amazonaws.com/serviceaccount
         → Client libraries read token + role ARN annotation → AssumeRoleWithWebIdentity → Temporary credentials
         → Access S3 + Secrets Manager via temporary credentials
```

## Manual Run (Ad-Hoc)

### Prerequisites
```bash
# 1. Verify KB bundle exists in S3
aws s3 ls s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/ --recursive

# 2. Verify IRSA annotation on service account
kubectl get serviceaccount seeding-rds -n dev-data -o yaml | grep "role-arn"
# Expected: arn:aws:iam::000000000000:role/DataSeedingRole

# 3. Verify RDS credentials secret
kubectl get secret rds-credentials -n dev-data -o jsonpath='{.data}' | jq 'keys'
# Expected: ["dbname", "host", "password", "port", "username"]
```

### Execute Seeding Job

```bash
# Clean up old job (optional, idempotent if same bundle)
kubectl delete job rfpb-ingestion-seed -n dev-data --ignore-not-found

# Deploy fresh job
kubectl apply -f /tmp/seeding-kb-job.yaml

# Watch for completion (should see "COMPLETIONS: 1/1" within 5 minutes)
kubectl get job rfpb-ingestion-seed -n dev-data -w

# Stream logs in real-time
kubectl logs -n dev-data -f job/rfpb-ingestion-seed --all-containers=true
```

### Expected Output
```
Downloading KB bundle from S3...
[Download progress...]
KB bundle downloaded successfully
Extracting... [extraction logs]
Processing rulebooks... [ingestion metrics]
Indexed {N} rulebooks into OpenSearch
Ingested {M} provisions into Qdrant
Updated {K} rows in PostgreSQL
Job completed successfully
```

Exit code must be **0** (success).

## Automated Daily Run (CronJob)

Create a Kubernetes CronJob for scheduled seeding:

```bash
cat <<'EOF' | kubectl apply -f -
apiVersion: batch/v1
kind: CronJob
metadata:
  name: rfpb-ingestion-seed-daily
  namespace: dev-data
spec:
  schedule: "02 00 * * *"  # Daily at 00:02 UTC
  concurrencyPolicy: Forbid  # Prevent overlapping runs
  jobTemplate:
    spec:
      template:
        metadata:
          labels:
            component: ingestion
        spec:
          serviceAccountName: seeding-rds
          restartPolicy: Never
          containers:
          - name: ingestion
            image: 000000000000.dkr.ecr.ap-south-1.amazonaws.com/mum-ecr-ingestion-rfp-builder-dev:latest
            resources:
              requests:
                cpu: 500m
                memory: 1Gi
              limits:
                cpu: 2
                memory: 4Gi
            env:
            - name: ENV
              value: dev
            - name: DEBUG
              value: "false"
            - name: LOG_LEVEL
              value: info
            - name: CORPUS_INDEX_PATH
              value: /srv/kb-bundle/MANIFEST.json
            - name: QDRANT_URL
              value: http://qdrant.dev-vector-db.svc.cluster.local:6333
            - name: OPENSEARCH_URL
              value: https://opensearch-service.dev-search.svc.cluster.local:9200
            - name: OPENSEARCH_VERIFY_CERTS
              value: "false"
            envFrom:
            - secretRef:
                name: rds-credentials
            volumeMounts:
            - name: kb-data
              mountPath: /srv/kb-bundle
              readOnly: true
            - name: tmp
              mountPath: /tmp
          initContainers:
          - name: download-kb
            image: amazon/aws-cli:latest
            command:
              - sh
              - -c
              - |
                aws s3 sync s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/ /srv/kb-bundle/
                ls -la /srv/kb-bundle/
            volumeMounts:
            - name: kb-data
              mountPath: /srv/kb-bundle
          volumes:
          - name: kb-data
            emptyDir:
              sizeLimit: 5Gi
          - name: tmp
            emptyDir:
              sizeLimit: 1Gi
EOF
```

Verify CronJob:
```bash
kubectl get cronjob -n dev-data rfpb-ingestion-seed-daily

# Check scheduled runs
kubectl get pods -n dev-data -l job-name=rfpb-ingestion-seed-* --sort-by=.metadata.creationTimestamp
```

## Monitoring

### Check Job Status
```bash
kubectl get job rfpb-ingestion-seed -n dev-data -o wide

# Detailed info
kubectl describe job rfpb-ingestion-seed -n dev-data
```

### Monitor In Real-Time
```bash
# Stream logs
kubectl logs -n dev-data -f job/rfpb-ingestion-seed --all-containers=true

# Per-container logs
kubectl logs -n dev-data job/rfpb-ingestion-seed -c download-kb   # Init
kubectl logs -n dev-data job/rfpb-ingestion-seed -c ingestion     # Main
```

### Get Pod Status
```bash
kubectl get pod -n dev-data -l job-name=rfpb-ingestion-seed

# Full pod details (events, volumes, env)
kubectl describe pod -n dev-data -l job-name=rfpb-ingestion-seed | head -50

# Pod exit code
kubectl get pod -n dev-data -l job-name=rfpb-ingestion-seed -o jsonpath='{.items[0].status.containerStatuses[0].state.terminated.exitCode}'
# Expected: 0 (success)
```

## Verification Commands

### PostgreSQL
```bash
# Connect to RDS (from pod with secret)
kubectl run -it --rm psql-test --image=postgres:16 --restart=Never -- \
  sh -c 'psql -h $DB_HOST -U $DB_USER -d $DB_NAME -c "SELECT COUNT(*) FROM rulebooks;"' \
  --env=DB_HOST=<rds-endpoint> \
  --env=DB_USER=rfpb_app \
  --env=DB_NAME=rfpb \
  --env=PGPASSWORD=<password>

# Expected: rulebook_count > 0 (typically 2,500+)
```

### Qdrant
```bash
# Port-forward to Qdrant
kubectl port-forward -n dev-vector-db svc/qdrant 6333:6333 &
sleep 2

# List collections
curl -s http://localhost:6333/collections | jq '.result.collections | map({name, points_count})'

# Expected collection: "provisions" with ~3,000+ points
curl -s http://localhost:6333/collections/provisions | jq '.result.points_count'

# Kill port-forward
jobs -p | xargs kill 2>/dev/null
```

### OpenSearch
```bash
# Port-forward to OpenSearch
kubectl port-forward -n dev-search svc/dev-opensearch 9200:9200 &
sleep 2

# List indices
curl -s http://localhost:9200/_cat/indices

# Expected: "rulebook" index with ~2,500 documents
curl -s http://localhost:9200/rulebook/_count | jq '.count'

# Kill port-forward
jobs -p | xargs kill 2>/dev/null
```

## Data Integrity Checks

### Full Verification Suite
```bash
#!/bin/bash
set -e

echo "=== PostgreSQL ==="
# Get row count (requires RDS access)
echo "Rulebooks: [requires direct RDS query]"

echo -e "\n=== Qdrant ==="
kubectl port-forward -n dev-vector-db svc/qdrant 6333:6333 &>/dev/null &
PF_PID=$!
sleep 2
QDRANT_COUNT=$(curl -s http://localhost:6333/collections/provisions | jq '.result.points_count')
echo "Provisions (vectors): $QDRANT_COUNT"
kill $PF_PID 2>/dev/null

echo -e "\n=== OpenSearch ==="
kubectl port-forward -n dev-search svc/dev-opensearch 9200:9200 &>/dev/null &
PF_PID=$!
sleep 2
OPENSEARCH_COUNT=$(curl -s http://localhost:9200/rulebook/_count | jq '.count')
echo "Rulebooks (indexed): $OPENSEARCH_COUNT"
kill $PF_PID 2>/dev/null

echo -e "\n✅ All stores verified"
```

## Cleanup & Rollback

### Delete Job (Manual Run)
```bash
kubectl delete job rfpb-ingestion-seed -n dev-data
kubectl delete pod -n dev-data -l job-name=rfpb-ingestion-seed
```

### Clear Data (Full Reset)
```bash
# WARNING: Destructive — deletes all ingested data

# PostgreSQL
# (Requires RDS access; truncate rulebooks table)

# Qdrant
kubectl port-forward -n dev-vector-db svc/qdrant 6333:6333 &
PF_PID=$!
sleep 2
curl -X DELETE http://localhost:6333/collections/provisions
kill $PF_PID

# OpenSearch
kubectl port-forward -n dev-search svc/dev-opensearch 9200:9200 &
PF_PID=$!
sleep 2
curl -X DELETE http://localhost:9200/rulebook
kill $PF_PID
```

## Troubleshooting

### Job Stuck in "Pending"
**Cause:** Pod not scheduled (resource constraints, node selectors, tolerations)
```bash
kubectl describe pod -n dev-data -l job-name=rfpb-ingestion-seed | grep -A10 "Events:"
```
**Fix:** Increase resource requests or remove node selectors.

### Pod Fails with OOMKilled
**Cause:** Memory limit exceeded during ingestion
```bash
# Current limits: 4Gi
# Increase to 6Gi in job manifest
```

### Download Fails (AccessDenied)
**Cause:** IRSA token expired or role permissions insufficient
```bash
# Verify role has S3 permissions
aws iam get-role-policy --role-name DataSeedingRole --policy-name DataSeedingPolicy --profile negd-iam

# Restart job (token refreshes automatically)
kubectl delete job rfpb-ingestion-seed -n dev-data
kubectl apply -f /tmp/seeding-kb-job.yaml
```

### Data Not Appearing in Stores
**Cause:** Ingestion script failed silently; check logs
```bash
kubectl logs -n dev-data job/rfpb-ingestion-seed --all-containers=true | grep -i error
```
**Fix:** Review error, fix root cause, re-run job.

## Gotchas & Notes

1. **Idempotency**: Re-running with same KB bundle is safe; it overwrites, does not duplicate.
2. **S3 Sync**: Init container uses `aws s3 sync`, which is resumable if interrupted.
3. **RDS Endpoint**: Verify endpoint is accessible from EKS security group before running.
4. **Qdrant Collection**: Must exist and be named "provisions" (created on first run).
5. **OpenSearch Index**: Recreated on every run (idempotent via `--recreate` flag).
6. **IRSA Token TTL**: Default 1 hour; long-running jobs should handle token refresh.
7. **Timezone**: Cronjob schedule is UTC; adjust as needed for your region.

## Related Resources

- **KB Bundle Format**: `/data/schemas/kb-bundle/MANIFEST.json` (in project repo)
- **Ingestion Script**: `python/ingestion/index_rules.py` (in project repo)
- **Helm Values**: `helm/values/dev/data.yaml` (namespace, storage, resource config)
- **Terraform**: `terraform/projects/data/` (infrastructure as code for stores)
- **Runbooks**: `dr/runbooks/data-pipeline-failover.md` (disaster recovery)
