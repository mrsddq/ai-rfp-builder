# KB Bundle Init Container Implementation — Summary

**Ticket:** RFPB-216 Phase 3b
**Commits:**
- `036eca9` — Init container + Helm/Terraform config
- `a7496f5` — Deployment guide

---

## What Was Built

A **Kubernetes init container** that downloads and unpacks KB data from S3 before the API container starts.

### Flow

```
Pod Startup (Kubernetes)
  ↓
[Init Container: download-kb-bundle]
  ├─ Image: amazon/aws-cli:latest
  ├─ Auth: Pod Identity (IRSA) via ServiceAccount annotation
  ├─ Action: aws s3 cp s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/negd-rfpb-data.zip /srv/kb/
  ├─ Action: unzip -q /srv/kb/negd-rfpb-data.zip -d /srv/kb
  ├─ Volume: emptyDir mounted at /srv/kb
  └─ Exit: Success (code 0)
  ↓
[API Container: main workload]
  ├─ Mounts: /srv/kb (volume from init container)
  ├─ Env vars: CORPUS_INDEX_PATH, PRECEDENTS_PATH, KB_RELEASE_PATH, RAW_SOURCE_DIR
  └─ Ready: Can load KB data at startup
```

---

## Files Changed

### Helm Templates

#### `helm/rfpb-platform/templates/api-deployment.yaml`
**Changes:**
- ✅ New init container: `download-kb-bundle` (runs aws-cli + unzip)
- ✅ Init container volumeMount: `/srv/kb` (emptyDir)
- ✅ KB env vars in API container: `CORPUS_INDEX_PATH`, `PRECEDENTS_PATH`, `KB_RELEASE_PATH`, `RAW_SOURCE_DIR`
- ✅ API volumeMount: `/srv/kb` (shares emptyDir from init container)
- ✅ Pod-level volume: `kb-bundle` (emptyDir type)

**Init container script logic:**
```bash
# Accepts helm values:
BUCKET = .Values.kbBundle.bucket       # mum-s3-mlops-rfp-builder-dev
ENV = .Values.kbBundle.env             # dev
PATH_PREFIX = .Values.kbBundle.path    # kb-bundle/
ZIP_FILE = .Values.kbBundle.zipFile    # negd-rfpb-data.zip

# Constructs S3 path and downloads
S3_PATH="s3://${BUCKET}/${PATH_PREFIX}${ZIP_FILE}"
aws s3 cp "${S3_PATH}" /srv/kb/
unzip -q /srv/kb/"${ZIP_FILE}" -d /srv/kb
```

#### `helm/rfpb-platform/templates/configmap.yaml`
**Changes:**
- ✅ Added ConfigMap entries:
  - `KB_BUNDLE_BUCKET`
  - `KB_BUNDLE_ENV`
  - `KB_BUNDLE_PATH`
  - `KB_BUNDLE_ZIP_FILE`

#### `helm/rfpb-platform/templates/serviceaccount.yaml`
**Changes:**
- ✅ Added support for annotations in ServiceAccount
- ✅ Includes Pod Identity annotation (IRSA role ARN)

---

### Helm Values

#### `helm/rfpb-platform/values.yaml`
**Changes:**
- ✅ New `kbBundle` section:
  ```yaml
  kbBundle:
    enabled: true
    bucket: "mum-s3-mlops-rfp-builder-dev"
    env: "dev"
    path: "kb-bundle/"
    zipFile: "negd-rfpb-data.zip"
  ```

---

### Terraform

#### `terraform/projects/services/rfpb-platform.tf`
**Changes:**
- ✅ Added helm `set` blocks for kbBundle configuration (bucket, env, path, zipFile)
- ✅ Added helm `set` block for ServiceAccount Pod Identity annotation
- ✅ All values reference Terraform variables for environment flexibility

#### `terraform/projects/services/variables.tf`
**Changes:**
- ✅ New variable: `kb_bundle_role_arn`
  - Description: "IAM role ARN for KB Bundle S3 access (init container)"
  - Type: string
  - Default: "" (optional; set per-env)

#### `terraform/projects/services/vars/dev.tfvars`
**Changes:**
- ✅ Set `kb_bundle_role_arn = "arn:aws:iam::000000000000:role/DataSeedingJobRole"`
  - References: base-infra's DataSeedingJobRole (has S3 read + KMS decrypt permissions)
  - IRSA: Pod Identity automatically assumes this role when pod starts

---

## How S3 Access Works

### Authentication Flow

```
1. Pod starts in dev-base namespace with ServiceAccount: rfpb-platform
2. ServiceAccount has annotation: eks.amazonaws.com/role-arn = DataSeedingJobRole ARN
3. EKS Pod Identity intercepts pod startup
4. Pod receives temporary AWS credentials (auto-mounted as env vars)
5. Init container runs `aws s3 cp` — uses those credentials automatically
6. No hardcoded keys, no secrets mounting required
```

### IAM Permissions (DataSeedingJobRole, from base-infra)

```json
{
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::mum-s3-mlops-rfp-builder-dev",
        "arn:aws:s3:::mum-s3-mlops-rfp-builder-dev/kb-bundle/*"
      ]
    },
    {
      "Effect": "Allow",
      "Action": [
        "kms:Decrypt"
      ],
      "Resource": [
        "arn:aws:kms:ap-south-1:000000000000:key/*"
      ]
    }
  ]
}
```

---

## Deployment

### Single Command (API only)

```bash
make tf-apply PROJECT=services ENV=dev TF_ARGS='-target=helm_release.rfpb_platform_apps_api'
```

### Verification

```bash
# Pod status
kubectl -n dev-base get pods -l component=api

# Init container logs
kubectl -n dev-base logs -l component=api -c download-kb-bundle

# KB files in pod
kubectl -n dev-base exec -it <pod-name> -- ls -lR /srv/kb

# Environment variables
kubectl -n dev-base exec -it <pod-name> -- env | grep KB
```

See `../runbooks/DEPLOY-KB-BUNDLE.md` for full guide.

---

## Key Design Decisions

| Decision | Reasoning |
|----------|-----------|
| **Init container (not sidecar)** | Only needed once at startup; no lifecycle overhead |
| **amazon/aws-cli image** | Minimal, pre-built, includes unzip. No Dockerfile needed |
| **Pod Identity (not secrets)** | Zero-trust: no hardcoded keys in pods or configs |
| **emptyDir (not persistent)** | KB is immutable snapshot; pod restart = fresh download |
| **ServiceAccount annotation** | Standard Kubernetes mechanism; works with EKS Pod Identity |
| **ConfigMap values** | Helm values layer; supports per-env overrides |
| **Terraform helm_release** | Infrastructure-as-code; consistent with repo convention |

---

## Environment Variables in API

Once KB bundle is unpacked, API container sees:

```bash
CORPUS_INDEX_PATH=/srv/kb/corpus/corpus_index.csv
PRECEDENTS_PATH=/srv/kb/precedents
KB_RELEASE_PATH=/srv/kb/extracted/RELEASE.json
RAW_SOURCE_DIR=/srv/kb/raw
```

Application code can now use these to load KB data:
- Corpus index for full-text search
- Precedents for case law/examples
- Release metadata for versioning
- Raw source for audit/debugging

---

## Multi-Environment Support

### To deploy to UAT/Prod:

1. **Update values files:**
   ```bash
   # terraform/projects/services/vars/uat.tfvars
   kb_bundle_role_arn = "arn:aws:iam::000000000000:role/DataSeedingJobRole"  # Same account for UAT

   # terraform/projects/services/vars/prod.tfvars
   kb_bundle_role_arn = "arn:aws:iam::000000000000:role/DataSeedingJobRole"  # Same account for Prod
   ```

2. **Verify S3 buckets exist:**
   ```bash
   aws s3 ls s3://mum-s3-mlops-rfp-builder-uat/kb-bundle/
   aws s3 ls s3://mum-s3-mlops-rfp-builder-prod/kb-bundle/
   ```

3. **Deploy:**
   ```bash
   make tf-apply PROJECT=services ENV=uat TF_ARGS='-target=helm_release.rfpb_platform_apps_api'
   make tf-apply PROJECT=services ENV=prod TF_ARGS='-target=helm_release.rfpb_platform_apps_api'
   ```

---

## Known Limitations

| Limitation | Mitigation | Timeline |
|-----------|-----------|----------|
| **No retry logic** | Pod restart via health check failure | Phase 4 (CronJob variant) |
| **No incremental sync** | Full re-download on every pod restart | Phase 5 (scheduled CronJob + sync) |
| **No init container timeout** | Default Kubernetes timeout (5m) | Phase 4 (add progressDeadlineSeconds) |
| **Single zip file only** | Upload multiple files in one .zip | Phase 4 (or split .zip handling) |

---

## References

- **Architecture:** `docs/RFPB-216-HANDOFF.md` (Phase 3b: Platform deployment)
- **Data Seeding:** `docs/DB-DATA-SEEDING-MIGRATION-JOB-PLAN.md` (Phase 6: KB seeding)
- **Deployment:** `../runbooks/DEPLOY-KB-BUNDLE.md` (step-by-step guide)
- **IAM Role:** `terraform/projects/base-infra/vars/dev.tfvars` (DataSeedingJobRole definition)
- **Helm Chart:** `helm/rfpb-platform/values.yaml` (defaults + per-env overrides)
