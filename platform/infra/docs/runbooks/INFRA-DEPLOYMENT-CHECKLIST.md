# Infrastructure Deployment Checklist

**Purpose:** Deploy a complete MLOps environment from scratch — whether on a new AWS account or in a different region of an existing account.

**Scope:** Single-region deployment (ap-south-1 or ap-south-2), all foundational and application layers
**Reference model:** dev environment (account 000000000000, fully tested and documented)
**Note:** Most phases are strictly sequential (Phase N output feeds Phase N+1 input); parallelization is limited to pre-flight setup.

---

## Deployment Checklist

- **Phase 0: Pre-flight (Manual, ~60 - 90 min)**
  - [ ] Org SCP attached
  - [ ] Permission boundary policy created
  - [ ] Terraform state S3 bucket created
  - [ ] AWS profile configured (`iam`) or access to a role with trust
  - [ ] EKS access policies attached
  - [ ] GPU vCPU quota verified
  - [ ] GPU whitelisting verified
  - [ ] Entity tag value decided
  - [ ] Backend bootstrap understanding confirmed
  - [ ] EKS access entry for operating identity

- **Phase 1: Networking (~45 - 60 min)**
  - [ ] VPC + subnets + IGW + NAT
  - [ ] VPC endpoints + dedicated SG
  - [ ] Karpenter discovery tags
  - [ ] Network re-plan verification (zero changes)

- **Phase 2: IAM & Foundations (~60 - 90 min)**
  - [ ] Base IAM roles (2a: boundary + 6 roles)
  - [ ] Buckets, KMS, ECR, Secrets Manager (2b)
  - [ ] Backend re-configuration (2c: switch to role assumption)

- **Phase 3: Kubernetes Control Plane & Operators**
  - [ ] EKS control plane (targeted apply)
  - [ ] Addons + system node group
  - [ ] Karpenter auto-scaler + 5 NodePools
  - [ ] Certificate Manager, External Secrets, NGINX, ALB Controller
  - [ ] Edge ALB + node security group (2-step: disable then enable binding)

- **Phase 3f: Storage (~15 min)**
  - [ ] gp3 StorageClass created

- **Phase 4: Data & Persistence**
  - [ ] RDS PostgreSQL + app users
  - [ ] OpenSearch operator + cluster
  - [ ] Qdrant vector database
  - [ ] Valkey cache

- **Phase 4a: Foundation IRSA Roles**
  - [ ] External Secrets IRSA role
  - [ ] KServe models IRSA role
  - [ ] Cert-manager IRSA role
  - [ ] Jenkins controller IRSA role

- **Phase 5: Application Layer**
  - [ ] Secrets & KServe setup
  - [ ] Gemma4 vLLM inference service
  - [ ] Ollama CPU (embeddings)
  - [ ] APISIX API gateway
  - [ ] Platform app services (Helm release)

- **Phase 6: Knowledge Base Seeding**
  - [ ] KB bundle uploaded to S3
  - [ ] Seeding job triggered
  - [ ] Data verified in RDS/Qdrant/OpenSearch

- **Phase 7 (Optional): Observability & Security (Deferred)**
  - [ ] Prometheus/Grafana/Loki/Tempo (auto-deployed)
  - [ ] Kyverno + Falco policies (conditional)
  - [ ] Linkerd mTLS (conditional, complex)
  - [ ] DCGM GPU metrics (conditional)

---

## Before You Start: One-Time Setup (Non-Terraform)

These steps happen once, before any Terraform runs. They're manual because Terraform can't bootstrap itself.

| Item | Owner | What It Does | Why You Need It |
|---|---|---|---|
| **EKS access entry** | AWS Account Admin | Create access entry for your operating IAM identity (the user/role you'll use to run `kubectl`), grant **AmazonEKSClusterAdminPolicy** (note: not `AmazonEKSAdminPolicy`, which excludes cluster-scoped resources). Without this every `kubectl` command in this document returns `Forbidden`. Configured in Terraform via `base-infra/vars/<env>.tfvars` → `additional_access_entries`. | First `kubectl` command happens in Phase 3d; if the entry doesn't exist, debugging stops immediately |
| **Org SCP attached** | AWS Account Admin (org account 000000000000) | Allow only ap-south-1/ap-south-2 regions; enforce tagging; block role creation without permission boundary | Prevents accidental deployment to wrong region or unguarded IAM drift |
| **Permission boundary policy** | AWS Account Admin | Create IAM policy named **exactly** `aisol-negd-rfpb-permission-boundary` | SCP references this by name; missing it means Terraform can't create roles and apply fails mid-process |
| **Terraform state S3 bucket** | AWS Account Admin | Create `mum-s3-rfp-builder-dev` (ap-south-1) with private access, S3-native locking enabled | Terraform needs somewhere to store state; no bootstrap script exists for this |
| **Local AWS profile** | Developer | Configure named profile `negd-iam` (plain IAM user, **not SSO**) | Makefile uses this to authenticate; never wrap it with `aws2-wrap` |
| **EKS access & SSO policies** | AWS Account Admin | Attach `aisol-negd-rfpb-eks-mlops-admin` and `aisol-negd-rfpb-eks-dev-access` via SSO | Controls who can manage the cluster later; follow `scripts/security/iam-access/EKS-N-AWS-ACCESS-SCOPES.md` exactly |
| **GPU vCPU quota request** | AWS Account Admin | Check AWS quota `L-DB2E81BA` (GPU-backed vCPUs). **Document conflicts**. Verify current before enabling GPU pools. Allow 24h lead time | Silent failures: if quota is 0 and GPU pools are enabled, pods sit `Pending` forever with no clear error |
| **Decide entity tag value** | Team | Use `entity=negd` or `entity=negd` (base-infra tfvars). **Pick one and stick to it** | SCP might deny untagged resources; IAM conditions match on entity tag. Mismatch silently voids KMS/Secrets policies |
| **DNS strategy (Optional: decide now or defer)** | DevOps/Architect | Two options: (1) **Route53 hosted zone in this account** (IaC, auto-scaled, requires MeitY nameserver delegation), or (2) **CNAME record via MeitY DNS admin** (simpler if no delegation). See `terraform/projects/platform/vars/dev.tfvars` → `route53_zone_id`. If Route53: create hosted zone, update tfvars with zone ID (e.g. like dev1 has `Z066247723DFOJG3BNEPO`). If CNAME: leave `route53_zone_id = ""` and provide ALB DNS to DNS admin. **Decision can be made later.** | Affects Phase 3e (ALB setup) but non-blocking; decision point before Phase 5 app deployment. Deferring doesn't block infrastructure — site will be accessible via ALB DNS immediately, friendly domain added after DNS decision |
| **Understand backend bootstrap** | DevOps/Architect | Every `backends/dev.tfbackend` (except network's) has three knobs: backend `assume_role` block (commented out), provider-level `assume_role_arn` (in tfvars, Phase 1 nullified), and `kubectl_role_arn` (Phase 2 set). See `base-infra/vars/dev.tfvars:687–703` for the full two-phase dance. Plan: (1) network & base-infra phase 1 with `assume_role_arn = null` (provider-level, in tfvars) and assume_role commented in backend, (2) after role exists, uncomment backend `assume_role` **and** set both `assume_role_arn` and `kubectl_role_arn` in tfvars, (3) `terraform init -reconfigure` all projects. Cleaner (recommended): use a dedicated bootstrap backend file per project without `assume_role`, apply that, then switch to the production backend with `assume_role` active | Mismatched knobs cause mid-apply failures after init succeeds (confusing) |

---

## Phase 1: Networking Foundation

**Goal:** VPC, subnets, internet routing, private AWS service access

**What breaks if you skip:** Nothing can reach the internet or AWS services without this

```bash
make tf-init  PROJECT=network ENV=<env>
make tf-plan  PROJECT=network ENV=<env> ALLOW_MY_IP=1
make tf-apply PROJECT=network ENV=<env>
```

| # | Component | Details | Critical Gotchas |
|---|---|---|---|
| 1.1 | VPC + 3 AZs (public/private/database subnets) | /16 CIDR, IGW, NAT (single per region), route tables | Foundation step; all other resources depend on it |
| 1.2 | **VPC interface endpoints + dedicated SG** | S3 gateway endpoint + 6 interface endpoints (EKS, KMS, Secrets Manager, ECR API, ECR DKR, STS) | **#1 ImagePullBackOff blocker.** Without the endpoint SG, nodes can't reach endpoints (appears as "Image not found" but really the endpoint is unreachable). Private DNS on interface endpoints means requests don't NAT-fallback; they just hang silently |
| 1.3 | Network tags for Karpenter discovery | Tags: `karpenter.sh/discovery`, `kubernetes.io/role/elb`, `kubernetes.io/role/internal-elb` on subnets | Later steps: Karpenter reads these tags to find where to launch nodes. If step 1.6 re-plans network and finds these tags gone, the next apply deletes them and Karpenter stops working days later (silent failure) |

**Key check after Phase 1:**
```bash
make tf-plan PROJECT=network ENV=<env>
# Should show: Plan: 0 to add, 0 to change, 0 to destroy
```
If it doesn't, stop and fix (provider ignore_tags mismatch or stale backend state).

---

## Phase 2: IAM, Encryption, and Bucket Foundation

### 2a: Base IAM Roles (Run as plain IAM user, not role)

**What it does:** Creates permission boundary and 6 service roles (Terraform, Jenkins, External Secrets, ALB controller, data seeding, app storage)
**Why separate:** A role can't create itself; boundary must exist before other roles reference it

```bash
# IMPORTANT: Comment out assume_role in backends/dev.tfbackend first
make tf-init  PROJECT=base-infra ENV=<env>
make tf-plan  PROJECT=base-infra ENV=<env> ALLOW_MY_IP=1 TF_ARGS="-target=module.iam"
make tf-apply PROJECT=base-infra ENV=<env>
```

**What happens here:**
- Permission boundary policy is created (allows only certain services/resources)
- `TerraformExecutionRole`, `JenkinsExecutionRole`, `ExternalSecretsRole`, `ALBControllerRole`, `DataSeedingJobRole`, `AppStorageRole` are created
- Pod Identity trust policies are created with **placeholder cluster ARN** (updated in phase 2c)

**Watch for:** If `iam:CreateRole` is denied mid-apply, you're missing the permission boundary or SCP is blocking (see "Before You Start" step 2).

### 2b: Buckets, Keys, Container Registry (Foundation)

**What it does:** Creates S3 buckets (system, assets, uploads, logs, traces, mlops), KMS keys, 9 ECR repos, 4 Secrets Manager secrets
**Why separate:** Needs real VPC CIDR to exist (foundation looks it up)

```bash
make tf-init  PROJECT=foundation ENV=<env>
make tf-plan  PROJECT=foundation ENV=<env> TF_ARGS="-var irsa_roles={} -var oidc_provider_arn='' -var oidc_provider_url=''"
make tf-apply PROJECT=foundation ENV=<env>
```

**What happens here:**
- S3 buckets created with encryption at rest (KMS), tagging, versioning
- KMS keys created for encryption
- ECR repos created (one per service: api, extraction, retrieval, web, ingestion, models, etc.)
- Secrets Manager secrets created (placeholders; will be populated later)

**Critical check:** `data.aws_subnets` filter must match real subnet Name tags. If you named them differently, the plan fails with "no subnets found matching CIDR `X`". Fix the Name tags in network output, then re-plan.

### 2c: Re-configure backends (switch to role assumption)

```bash
# Now uncomment assume_role in all backends/dev.tfbackend files
terraform init -reconfigure -backend-config=backends/dev.tfbackend -chdir=terraform/projects/network
terraform init -reconfigure -backend-config=backends/dev.tfbackend -chdir=terraform/projects/base-infra
terraform init -reconfigure -backend-config=backends/dev.tfbackend -chdir=terraform/projects/foundation
# ... repeat for data, services, audit, cicd
```

From now on, Terraform assumes the `TerraformExecutionRole` automatically.

---

## Phase 3: Kubernetes Control Plane & Operators

**Goal:** EKS cluster, addon policies, node pools, cert-manager, external-secrets, ingress, pod-identity
**Activity:** most of this is EKS spinning up
**What breaks if you skip:** No cluster to deploy anything to

### 3a: EKS Control Plane (Targeted apply — must use `-target`)

**Why targeted?** The `kubernetes` and `helm` providers try to connect to the cluster endpoint. If cluster doesn't exist yet, the plan fails before anything is created.

```bash
make tf-plan PROJECT=base-infra ENV=<env> ALLOW_MY_IP=1 TF_ARGS="-target=module.eks_cluster"
make tf-apply PROJECT=base-infra ENV=<env>
```

**What happens:**
- EKS cluster `mum-k8s-rfp-builder-dev` (v1.36) is created
- OIDC provider is created (for pod identity)
- KMS key for secrets encryption is created
- Control plane logs are sent to CloudWatch

**If plan shows helm_release or kubernetes resources:** The target didn't work; stop and check your TF_ARGS syntax.

### 3b: Addons & System Node Group

```bash
make tf-plan  PROJECT=base-infra ENV=<env> TF_ARGS="-target=module.eks_cluster,module.eks_addons,module.eks_managed_node_group_system"
make tf-apply PROJECT=base-infra ENV=<env>
```

**What happens:**
- vpc-cni addon (networking)
- eks-pod-identity-agent addon (enables Pod Identity for all pods)
- kube-proxy, coredns, ebs-csi-driver addons
- System managed node group (2–4× m6i.large, EBS-optimized) for system pods
- Pod Identity roles for addons (allows addons to assume AWS roles)

**Failure mode:** If addon Pod Identity roles are missing, EBS CSI addon won't be able to provision volumes. Pods requesting PVCs hang `Pending` silently.

### 3c: Karpenter Auto-Scaler

```bash
make tf-plan  PROJECT=base-infra ENV=<env>
make tf-apply PROJECT=base-infra ENV=<env>
```

**What happens:**
- Karpenter 1.14.1 control plane deployed (`kube-system` namespace)
- 5 NodePools created (general-dev, app-dev, mlops-dev, memworker-dev, gpu-dev)
- EC2NodeClasses tie NodePools to instance families, subnets, security groups
- GPU NodePool pinned to g6e families **without AZ pin** — **g6e unavailable in ap-south-1c** (if you need GPU in all 3 AZs, this fails; document the limitation)
- nvidia-device-plugin DaemonSet in kube-system (GPU node advertising)

**Watch for:**
- Karpenter chart version must be exactly `1.14.1`, not `v1.14.1` (plan fails on version mismatch)
- GPU pool only works if quota is non-zero (see "Before You Start" step 6)

### 3d: Certificate Manager, External Secrets, NGINX, ALB Controller

```bash
make tf-plan  PROJECT=platform ENV=<env>
make tf-apply PROJECT=platform ENV=<env>
```

**What happens:**
- cert-manager 1.21.1 (`platform-system`) — generates TLS certificates for webhooks
- external-secrets 2.9.0 (`platform-system`) — syncs secrets from AWS Secrets Manager to Kubernetes
- F5 nginx-ingress 2.6.4 (`platform-system`) — handles HTTP routing
- aws-load-balancer-controller 1.17.1 (`platform-system`) — manages ALB/NLB from Kubernetes
- Pod Identity associations for external-secrets and ALB controller
- 5 app namespaces (`dev`, `dev-core`, `dev-ai-inference`, `dev-monitoring`, `dev-data`)
- StorageClasses, NetworkPolicies, RBAC

**Critical fix needed before this:** Check `platform/vars/dev.tfvars` (line 125–132). The `namespaces` map deliberately omits `platform-system` by design — cicd's `create_platform_system_namespace = true` creates it, and platform Helm releases use `create_namespace = false` to avoid ownership collisions. **For a new environment:** ensure both conditions hold:
- Declare `platform-system` in `platform/vars/<env>.tfvars` namespaces map (steady-state ownership)
- Set `create_platform_system_namespace = false` in `cicd/vars/<env>.tfvars` (let platform own it)

For existing dev: **change nothing** — the current state has a temporary ownership split documented at `platform/vars/dev.tfvars:125`.

**Gotcha:** `platform/vars/base.tfvars` has `aws-load-balancer-controller` defined **twice** (lines 258 and 321). Dev tfvars replaces the map entirely so it's harmless locally, but any env that inherits base will try to create it twice. Fix before extending to other environments.

### 3e: Edge ALB + Node Security Group Ingress

```bash
# STEP 1: Apply with ALB disabled
make tf-plan  PROJECT=platform ENV=<env> TF_ARGS="-var enable_edge_binding=false"
make tf-apply PROJECT=platform ENV=<env>

# STEP 2: Enable ALB and binding
make tf-plan  PROJECT=platform ENV=<env>
make tf-apply PROJECT=platform ENV=<env>
```

**What happens:**
- Public ALB created (listens on :80, no HTTPS yet — add TLS/cert later)
- Node security group ingress rule added (allows ALB to reach :30000–32767 NodePort range)
- TargetGroupBinding CR allows ingress-controller to register nodes with the ALB

**Critical:** `edge_alb_ingress_cidr_blocks` is **empty by design and must be filled with YOUR current IP, not a range**. Terraform rejects `create=true` with empty list. Recommended procedure:
```bash
MY_IP=$(curl -s https://checkip.amazonaws.com)
# Add to vars/dev.tfvars: edge_alb_ingress_cidr_blocks = ["${MY_IP}/32"]
# After applying, REVERT the file to [] to keep the repo clean
# Note: Reverting the file does NOT revoke the live SG rule; it persists until the next apply
```

**Also:** `edge_alb_backend_security_group_id` is a hardcoded `sg-xxxxx` placeholder. Replace it with real node SG ID:
```bash
terraform output -raw node_security_group_id -chdir=terraform/projects/base-infra
# Copy that value into vars/dev.tfvars: edge_alb_backend_security_group_id = "sg-xxxx"
```

---

## Shared Certificates for Non-Prod (terraform/projects/shared-certs)

**Goal:** Provide the ACM certificate(s) that `platform`'s edge ALB listener (Phase 3e above) attaches for HTTPS. Certificate issuance was deliberately moved **out** of `platform` and into its own project (RFPB-216) so no single environment's state owns a certificate another environment's listener depends on.

**Two independent workspaces, not one certificate for everything:**

| Workspace | Account | Domain | SAN | Validation |
|---|---|---|---|---|
| `nonprod` | 000000000000 (NEGD) | `negd.in` | `*.negd.in` | Externally managed by MeitY/NIC — no Route53 zone this project controls. Created `PENDING_VALIDATION`; hand off the CNAME via `terraform output validation_record` |
| `dev1-nonprod` | 000000000000 (hubble-dev) | `airfpb.aisolutions.cactuslabs.io` | `*.airfpb.aisolutions.cactuslabs.io` | Self-validated — dev1 owns the Route53 zone (`Z066247723DFOJG3BNEPO`); `terraform apply` creates the CNAME and waits for `ISSUED` |

```bash
make tf-init  PROJECT=shared-certs ENV=nonprod   # or ENV=dev1-nonprod
make tf-plan  PROJECT=shared-certs ENV=nonprod
make tf-apply PROJECT=shared-certs ENV=nonprod
terraform output certificate_arn -chdir=terraform/projects/shared-certs   # feed into platform's edge_alb.existing_certificate_arn
```

### Dev checklist (completed)

- [x] ACM certificate created for `*.negd.in` (nonprod workspace), account 000000000000, ap-south-1
- [x] Validation CNAME handed off to NIC and live — certificate reports `ISSUED`
- [x] `platform/vars/dev.tfvars`: `edge_alb.existing_certificate_arn` set to `arn:aws:acm:ap-south-1:000000000000:certificate/f51d393d-004f-43c2-bfa7-37a82411de86`
- [x] `edge_dns_externally_managed = false` in dev.tfvars now that there's nothing left to escape-hatch for HTTPS gating (DNS is still NIC-owned; this flag no longer affects HTTPS — see `ARCHITECTURE.md` Section 13)
- [x] HTTPS (`:443`) listener live on the edge ALB; HTTP (`:80`) kept live in parallel during cutover
- [x] `edge_alb.ingress_cidr_blocks = ["0.0.0.0/0"]` — public, since dev holds no real data; HTTP and HTTPS currently share one SG rule (splitting them is unscoped follow-up work)
- [x] External DNS (MeitY/NIC) resolving `dev-rfpbuilder.negd.in` to the ALB

### Test & UAT readiness — what must be true before applying the cert to their ALBs

- [ ] Test/UAT edge ALB exists (own Phase 3e run for that environment) — certificate creation is independent and can precede this
- [ ] Confirm `test-rfpbuilder.negd.in` / `uat-rfpbuilder.negd.in` (or whatever hostnames are chosen) fall under the `*.negd.in` wildcard SAN — one label deep only, per RFC 9525 (`v1.api.test-rfpbuilder.negd.in` would NOT match)
- [ ] `platform/vars/<env>.tfvars` sets `edge_alb.existing_certificate_arn` to the **same** nonprod wildcard ARN dev uses — no new `shared-certs` apply needed, this is a pure consumer step
- [ ] Decide `edge_alb.ingress_cidr_blocks` deliberately for that environment — dev's `0.0.0.0/0` was accepted because dev holds no real data; test/UAT should default to a real allow-list unless the same "no real data yet" condition holds
- [ ] Decide HTTP (`:80`) posture per environment — dev kept both listeners live during cutover; test/UAT should plan when (or whether) to go HTTPS-only
- [ ] No `shared-certs` state change required to onboard test/UAT onto the `nonprod` workspace's certificate — this is the whole point of the shared wildcard design

### Production prerequisites

- [ ] **Separate certificate, not a SAN added to the nonprod wildcard.** Adding a production hostname to the existing `*.negd.in` certificate would mean a production listener and dev's listener trust the same ACM resource — a non-prod-scoped `terraform destroy` or rotation event must never be able to affect prod TLS
- [ ] **Separate account and/or region boundary.** ACM certificates are regional and account-local; a prod certificate needs its own `shared-certs` workspace (e.g. `prod`) with its own `backends/prod.tfbackend`, its own `assume_role_arn` targeting the production account, following the same `nonprod`/`dev1-nonprod` pattern of one workspace per account
- [ ] **Cross-account validation has no shortcut.** There is no mechanism to migrate or share a validation token across accounts — a production ACM certificate issues its own distinct DNS validation CNAME even for the same parent zone, so the external DNS admin hand-off (Dependencies & Blockers, Section 7 of `ARCHITECTURE.md`) must be repeated for prod, as its own change
- [ ] **DNS ownership model for prod may differ from nonprod's.** Confirm with the MeitY/NIC admin team whether production hostnames live under the same `negd.in` zone (externally managed, hand-off CNAME) or a different arrangement before assuming the `nonprod` workspace's posture carries over
- [ ] Plan the go-live as a dependent milestone (on the external DNS admin's publishing cadence), not a dated one — same caveat as nonprod, Section 7 of `ARCHITECTURE.md`

### Renewal automation (not yet built)

- [ ] **CloudWatch alarm on the ACM `DaysToExpiry` metric**, per certificate (nonprod wildcard, dev1-nonprod wildcard, and any future prod certificate) — this does not exist in Terraform yet; `ARCHITECTURE.md` Section 6 flags it as the single highest-value follow-up
- [ ] Confirm who receives the alarm notification and what the response runbook is — DNS-validated renewal is automatic on AWS's side but **silent**: ACM begins renewal ~60 days before expiry and the cert keeps working until actual expiry, giving roughly a 45-day remediation window after the first failed renewal attempt, but only if someone is watching
- [ ] Document for the external DNS admin that the validation CNAME is **permanent**, not a one-time proof — ACM re-reads it at every renewal; a record removed after initial validation silently breaks the next renewal cycle

### Gotchas

- **Seeding role naming / permission boundary.** `platform/seeding.tf`'s `DataSeedingRole` creation is denied by the account's `aisol-negd-rfpb-permission-boundary` (`DenyRoleWriteWithoutBoundary` in `base-infra/locals.tf`) because the role resource does not set `permissions_boundary`. Not a certificate issue, but it was found and gated (`var.enable_seeding_role = false` in dev) in the same change set that did the SSL decoupling. Not blocking for SSL/DNS; tracked as an RFPB-217 follow-up. See `ARCHITECTURE.md` Section 13 for the full root cause.
- **Validator coupling.** `platform/variables.tf`'s `edge_hostname`/`route53_zone_id` validation and `platform/locals.tf`'s `edge_https_enabled` local both used to read `edge_dns_externally_managed` — one flag serving two unrelated concerns (DNS-write capability vs. HTTPS readiness). Fixed by decoupling `edge_https_enabled` to depend only on certificate presence (`existing_certificate_arn != ""`). See `ARCHITECTURE.md` Section 13.
- **`edge_dns_externally_managed` is not a certificate flag.** It only controls whether this project attempts to write a Route53 ALIAS record. For `negd.in` it stays `true` conceptually (NIC owns DNS) regardless of HTTPS status — do not flip it to try to "enable HTTPS"; set `edge_alb.existing_certificate_arn` instead.
- **Wildcards match exactly one DNS label.** `*.negd.in` covers `dev-rfpbuilder.negd.in` but not a second-level name like `v1.api.dev-rfpbuilder.negd.in` — relevant when choosing test/UAT/prod hostnames against this certificate.

---

## Phase 3f: Fix Missing gp3 StorageClass (Before Data Layer)

**Critical:** OpenSearch, Qdrant, and ClickHouse all request `storageClassName: gp3`, but **gp3 StorageClass does not exist yet**. PVCs hang `Pending` forever until it's created.

For a new environment, add gp3 to `platform/vars/<env>.tfvars` storage_classes map:
```hcl
storage_classes = [
  {
    name = "gp3"
    provisioner = "ebs.csi.aws.com"
    parameters = {
      type = "gp3"
      iops = "3000"
      throughput = "125"
    }
  }
]
```

Alternatively, manually apply the manifest:
```bash
kubectl apply -f k8s/storage-classes/gp3.yaml
```

(Note: In existing environments where gp3 is managed externally, add it carefully to avoid duplicate StorageClass errors. New environments should own it via Terraform.)

---

## Phase 4: Data & Persistence Layer

**Goal:** Databases, search/cache backends, secrets, app user provisioning
**Activity:** mostly waiting for services to become ready
**What breaks if you skip:** Apps have nowhere to store data

```bash
make tf-init  PROJECT=data ENV=<env>
make tf-plan  PROJECT=data ENV=<env>
make tf-apply PROJECT=data ENV=<env>
```

### 4.1: RDS PostgreSQL

**What happens:**
- PostgreSQL 17 (single-AZ, `db.t3.micro`, 20 GB initial storage, auto-expand to 50 GB)
- Master user created (admin-only)
- 3 app-specific users created (apisix, keycloak, rfpb_app) each with their own database
- Ingress: must allow **both cluster SG and node SG** (Karpenter nodes only have node SG, not cluster SG)

**Failure mode:** If RDS ingress only allows cluster SG, pods on Karpenter nodes can't connect (silent connection timeout). If only node SG, system pods fail. Need both.

**Critical gotcha:** DB subnet group is owned by **network project** (`create_db_subnet_group = false` in data), not base-infra. If network step is missing, RDS creation fails.

### 4.2: OpenSearch Operator + Cluster

**What happens:**
- OpenSearch operator 3.0.2 deployed in `dev-data`
- OpenSearch cluster 3.3.0 (3 all-in-one nodes, 10 GiB each)
- **Requires gp3 StorageClass** (see step 4.4)

**Bootstrap gotcha:** The operator's bootstrap: block is intentionally stripped to avoid a finalizer that locks the cluster during migration. If this is your first OpenSearch deploy, that's fine. If migrating an existing cluster, you need custom handling.

### 4.3: Qdrant Vector Database

**What happens:**
- Qdrant 1.19.0 deployed in `dev-data`
- 5 GiB persistent volume (requires gp3)
- Collection name **must be exactly `provisions`** (seeding pipeline expects this name)

### 4.4: Valkey (Redis replacement)

**What happens:**
- valkey-operator deployed
- Valkey instance created
- Caches session data, app query results


---

## Phase 4a: Foundation Apply-2 (IRSA Roles)

**What it does:** Creates IAM roles for external-secrets, kserve-models, cert-manager, and jenkins-controller that services depend on.
**Why separate:** Phase 2b deliberately neutralized IRSA; now that OIDC exists, it must be created.

```bash
# Get real OIDC values from base-infra output
OIDC_ARN=$(terraform output -raw oidc_provider_arn -chdir=terraform/projects/base-infra)
OIDC_URL=$(terraform output -raw oidc_provider_url -chdir=terraform/projects/base-infra)

# Update foundation/vars/dev.tfvars with real values (do not commit)
make tf-plan  PROJECT=foundation ENV=<env> TF_ARGS="-var oidc_provider_arn=$OIDC_ARN -var oidc_provider_url=$OIDC_URL"
make tf-apply PROJECT=foundation ENV=<env>
```

**What happens:**
- `external-secrets-irsa` role (allows ESO to read Secrets Manager)
- `kserve-models-irsa` role (allows KServe model pods to read S3)
- `cert-manager-irsa` role (allows cert-manager webhooks)
- `jenkins-controller-irsa` role (allows Jenkins to assume Terraform role)

**Critical:** Phase 5 services must create `kserve-sa` in `<env>-ai-inference` annotated with the `kserve-models` role ARN. Verify:
```bash
kubectl get sa -n <env>-ai-inference kserve-sa -o yaml | grep role-arn
# Should show the annotation with the real role ARN
```

---

## Phase 5: Application Layer

**Goal:** KServe inference, model serving, platform services (api, extraction, retrieval, web, ingestion)
**Activity:** Mostly observing provisioning logs
**What breaks if you skip:** No user-facing services

### 5.1: Secrets & KServe Setup

```bash
make tf-init  PROJECT=services ENV=<env>
make tf-plan  PROJECT=services ENV=<env>
make tf-apply PROJECT=services ENV=<env>
```

**What happens:**
- `services-secretstore` ClusterSecretStore (pulls secrets from AWS Secrets Manager)
- JWT secret, DB credentials, OCR API keys synced as Kubernetes Secrets
- KServe CRD, controller, and ServiceAccount (enables ML model serving)
- Gemma4 vLLM InferenceService (1 GPU-backed replica) in `dev-ai-inference`
- Ollama CPU (BGE-M3 embeddings) in `dev-ai-inference`
- APISIX API gateway in `dev-core`

**Conflict to resolve:** Both `platform/gateway.tf` and `services/apisix.tf` deploy APISIX. Choose one owner. **Delete `platform/gateway.tf`'s APISIX wiring before services apply**, or Terraform sees a conflict.

### 5.2: Platform App Services (Helm Release)

```bash
# Ensure all images are pushed to ECR first (see next section)
# Then apply services again to deploy apps
make tf-apply PROJECT=services ENV=<env>
```

**What happens:**
- rfpb-platform Helm release (installs api, extraction, retrieval, web, ingestion Job)
- Each service gets its own container, reads config from ConfigMap, connects to backends

**Critical: Image tags**
- `values.yaml` defaults to `tag: latest`
- `latest` **does not exist in ECR** — you must build and push first
- Dev currently pins all 5 services to commit SHA `7a2dac5`
- For a new account: build, tag with commit SHA or version, push to ECR, then set overrides:

```bash
make tf-plan PROJECT=services ENV=<env> TF_ARGS="-var 'rfpb_platform_overrides={\"api.image.tag\":\"abc1234\",\"extraction.image.tag\":\"abc1234\", ...}'"
```

Or update `vars/dev.tfvars` with real image tags.

**Build & Push Script:**
```bash
cd negd-rfpb-platform
./scripts/build-push.sh all dev              # Builds all 5 services, tags with git SHA
./scripts/build-push.sh api dev v1.0.0       # Builds single service with custom tag
```

---

## Phase 6: Knowledge Base Seeding

**Goal:** Populate RDS, Qdrant, OpenSearch with KB data
**Activity:** one-shot jobs
**What breaks if you skip:** Platform services run but have no data to query

**Prerequisites:**
- RDS ready (Phase 4)
- Qdrant ready with `provisions` collection (Phase 4)
- OpenSearch ready (Phase 4)
- Ollama CPU running (Phase 5)
- KB bundle uploaded to S3 (`s3://mum-s3-mlops-rfp-builder-dev/kb-bundle/latest/`)
- `DataSeedingJobRole` exists (created in Phase 2a)

**Run seeding job:**
```bash
# Trigger the seeding job manually (one-time per environment)
# Note: Namespace is dev-ingestion (per KB seeding job); not the general dev namespace
kubectl apply -f k8s/ingestion-jobs/kb-seeding-job.yaml

# Monitor logs
kubectl logs -f job/rfpb-kb-seeding -n dev-ingestion

# Verify data landed (connect to RDS endpoint directly, not port-forward)
# Get the RDS endpoint: terraform output -raw rds_endpoint -chdir=terraform/projects/data
psql -h <RDS_ENDPOINT> -U rfpb_app -d rfpb -c "SELECT COUNT(*) FROM rulebooks;"

# Check Qdrant
kubectl port-forward svc/qdrant 6333:6333 -n dev-data
curl http://localhost:6333/collections/provisions  # Should return collection info

# Check OpenSearch
kubectl port-forward svc/opensearch 9200:9200 -n dev-data
curl -u "${LANGFUSE_PUBLIC_KEY}:${LANGFUSE_SECRET_KEY}" http://localhost:9200/_cat/indices  # Should list kb-* indices
```

**After seeding:** All three databases should have data; retrieval service can fetch vectors; api service can query rules.

**Known gap:** KB seeding currently lives outside Terraform (raw manifests). This contradicts the repo's Terraform-only convention and is documented as a known inconsistency to resolve in Phase 2.

---

## Phase 7 (Optional, MVP): Observability & Service Mesh

These are included in application deployment but marked as "check if enabled":

| Component | Project | Current Status | To Enable |
|---|---|---|---|
| Prometheus + Grafana + Loki + Tempo | `services` | Deployed unconditionally | Already running; **action required:** Rotate the committed Grafana admin password from `"changeme"` (hardcoded in `services/observability.tf:34,133`). This is a code change, not config, and violates the project security policy. Also: only ServiceMonitor/PrometheusRule CRs are gated (`var.enable_crs`); metrics stack always deploys. |
| Kyverno + Falco security policies | `platform` | Off (dev tfvars omits them from base map) | Add back to tfvars; **fix Kyverno registry pattern first** — policy file `policies/kyverno/restrict-registries.yaml` allows `meity-mlops-*` but real repos are `negd-rfpb-*`, `api`, `extraction`, etc. Also live workloads run Docker Hub (`vllm/vllm-openai`, `busybox`), so the fix is broader than regex. Applying as-is blocks every pod. |
| Linkerd service mesh (mTLS) | `platform` | Off (`enable_service_mesh=false`) | Requires cert-manager (exists), root CA cert chain, trust-roots ConfigMap. See `docs/runbooks/linkerd-control-plane-bootstrap.md` for full setup. Skip if not required for MVP. |
| DCGM GPU metrics | `platform` | Off | Only needed if you want per-GPU metrics in Prometheus |

---

## Health Check: Verify Everything Deployed

```bash
# Check namespaces
kubectl get ns
# Should show: default, kube-system, kube-public, kube-node-lease, platform-system,
#              dev, dev-core, dev-ai-inference, dev-monitoring, dev-data

# Check core operators
kubectl get pods -n platform-system
# Should show: cert-manager, external-secrets, nginx-ingress, aws-load-balancer-controller

# Check nodes (should auto-scale)
kubectl get nodes
# Should show: 1 system node + any Karpenter-launched nodes

# Check app services
kubectl get svc -n dev
# Should show: rfpb-api, rfpb-extraction, rfpb-retrieval, rfpb-web

# Check PVCs bound
kubectl get pvc -A
# Should show: opensearch-data, qdrant-data all in "Bound" state

# Test end-to-end (after KB seeding)
kubectl port-forward svc/rfpb-api 8080:8080 -n dev
curl http://localhost:8080/health
# Should return: { "status": "healthy" }
```

---

## Top 10 Things That Break (and How to Spot Them)

**Ranked by frequency and painfulness:**

1. **ImagePullBackOff on every pod**
   - Cause: VPC interface endpoints unreachable (endpoint SG missing)
   - Symptom: `error pulling image`, no clear reason
   - Fix: Add endpoint SG to all interface endpoints (Step 1.2)

2. **OpenSearch/Qdrant/RDS PVCs stuck Pending**
   - Cause: gp3 StorageClass doesn't exist
   - Symptom: PVC status shows `Pending` forever, no events
   - Fix: Apply gp3 StorageClass or add to Terraform (Step 4.5)

3. **Platform services don't deploy**
   - Cause: `platform-system` namespace missing
   - Symptom: Helm release fails with "namespace not found"
   - Fix: Ensure platform/vars/dev.tfvars includes platform-system in namespaces map (Step 3d)

4. **Terraform init fails with "role doesn't exist"**
   - Cause: Backend assume_role active before TerraformExecutionRole created
   - Symptom: `error: NoCredentialProviders available` or `AssumeRoleUnauthorizedOperation`
   - Fix: Comment out assume_role in backends until Phase 2a completes, then uncomment (Step 2c)

5. **EKS apply fails on provider error**
   - Cause: Tried to apply all base-infra at once; providers tried to connect before cluster existed
   - Symptom: Plan succeeds, apply fails on any kubernetes/helm resource before EKS cluster
   - Fix: Use `-target=module.eks_cluster` on first apply (Step 3a)

6. **GPU pods stay Pending**
   - Cause: GPU vCPU quota is 0 or g6e instances unavailable in your AZ
   - Symptom: GPU pod shows `Pending`, no pod events, but node isn't the issue
   - Fix: Check quota (Step 0.6), or pin gpu-dev NodePool to AZs with g6e capacity

7. **RDS connection timeouts from app pods**
   - Cause: RDS security group missing node SG (only has cluster SG)
   - Symptom: App pod logs show "connection timeout", but you can connect from system pods
   - Fix: Add node SG to RDS ingress rule (Step 4.1)

8. **Karpenter stops launching nodes after first week**
   - Cause: Network re-plan removed Karpenter discovery tags
   - Symptom: Pods sit Pending, new nodes never launch, existing nodes at capacity
   - Fix: Ensure network provider config has `ignore_tags` with Karpenter tags (Step 1.3), then re-plan network (Step 1.6)

9. **Nothing deploys from CI/Jenkins**
   - Cause: Chart path is absolute local filesystem (works on developer machine, breaks in Jenkins)
   - Symptom: Jenkins deploy fails on "chart not found" or "remote repository not found"
   - Fix: Package Helm chart to ECR OCI registry; update chart reference (Step 5.2)

10. **All pods denied by Kyverno**
    - Cause: Kyverno `restrict-image-registries` policy has wrong ECR repo pattern
    - Symptom: All pods show `CreateContainerConfigError`, deny reason mentions image registry
    - Fix: Fix regex in kyverno/policies/restrict-image-registries.yaml (Phase 7)

---

## Command Reference

```bash
# All together: plan then apply a project
make tf-init   PROJECT=<p> ENV=<env>
make tf-plan   PROJECT=<p> ENV=<env> [ALLOW_MY_IP=1] [TF_ARGS="..."]
make tf-apply  PROJECT=<p> ENV=<env>

# Specific project targets (ORDERED)
make tf-apply  PROJECT=network ENV=<env>
make tf-apply  PROJECT=base-infra ENV=<env>
make tf-apply  PROJECT=foundation ENV=<env>
make tf-apply  PROJECT=platform ENV=<env>
make tf-apply  PROJECT=data ENV=<env>
make tf-apply  PROJECT=cicd ENV=<env>        # Run BEFORE platform — this project creates platform-system
make tf-apply  PROJECT=services ENV=<env>

# Build and push Docker images
cd negd-rfpb-platform
./scripts/build-push.sh all dev                    # All 5 services, tag with git SHA
./scripts/build-push.sh api dev v1.0.0            # Single service, custom tag
./scripts/build-push.sh all dev DRY_RUN=1         # Preview without pushing
```

---

## Multi-Environment Extension (UAT/Prod)

Once dev is stable, repeat this checklist for UAT and Prod:

1. **Phase 0:** Adjust `entity` tag and region settings; verify quotas (UAT: 2× g5.2xlarge; Prod: full GPU fleet)
2. **Phase 1–2:** Run network, base-infra, foundation with UAT/Prod tfvars
3. **Phase 3–5:** Run platform, data, services same as dev
4. **Additional:** Prod should have Linkerd mTLS enabled, WAF on ALB, Kyverno policies active

Each environment is isolated (separate state files, separate AWS resources, separate Secrets Manager secrets). **Never reuse dev's state or secrets for other environments.**

---

## DR Region Setup (ap-south-2)

**Status: Not ready for cold-start.** Four structural blockers:

1. **Access:** `negd-iam` profile has no EC2 permissions in ap-south-2 (AccessDenied documented in `docs/aws-gpu-quota-analysis.md`). DR readiness cannot be assessed until access is granted.
2. **Incomplete infrastructure:** `terraform/projects/data/rds-replica.tf` has explicit TODOs — no DB subnet group, no KMS key, no security group in ap-south-2. The cross-region replica is not deployable as-is.
3. **Region-specific gotchas:** ap-south-2 is an **opt-in region** requiring account enablement, uses STS token v2, and has materially thinner GPU instance-family coverage. CRR (cross-region replication) requires versioning + multi-region KMS strategy, not yet scoped.
4. **Runbooks are stubs:** `dr/runbooks/` (data-restore.md, rds-recovery.md) and `dr/automation/validate-dr-readiness.sh` are 0 bytes.

**For now:** Use the ap-south-1 checklist above as a reference, but treat DR as a Phase 2 initiative pending access fixes and infrastructure completeness.

---

## Known Issues & Deferred Work

| Issue | Blocker? | Workaround |
|---|---|---|
| `audit` project has no tfvars files | No | Author audit/{base,dev,uat,prod}.tfvars before deploying |
| `audit` project missing `<env>-security` namespace | No | Add security namespace to platform/vars tfvars |
| Duplicate ClickHouse operator install paths in `data` | Minor | One path will fail; remove the duplicate before cold-start apply |
| Duplicate `rfpb-platform` release owners (`services` vs `rfpb-platform-apps`) | Yes | Pick one project as owner; delete from the other |
| Duplicate APISIX deployment (`platform/gateway.tf` vs `services/apisix.tf`) | Yes | **Do not delete blindly.** Ownership is per environment: check which flag is on in your target env's tfvars (`enable_api_gateway` in platform, or the `services` deployment). For a new env, pick one owner and disable the other. |
| Hardcoded `sg-xxxxx` ALB backend SG in dev tfvars | Yes | Replace with real node SG ID from terraform output |
| Hardcoded OIDC ARN placeholder in foundation tfvars | Yes | Replace with real OIDC ARN from base-infra output after Phase 3a |
| Kyverno registry policy blocks all images as-is | Yes | Fix path to `policies/kyverno/restrict-registries.yaml` and audit the allow pattern. Current policy denies every real image in the cluster. Also fix: live workloads run Docker Hub images (`vllm/vllm-openai`, `busybox:1.35`) and Jenkins agents pull intentionally from Docker Hub; the fix must account for both. |
| Linkerd setup complex (multiple CAs, issuers, certs) | No | Guide exists; enable only if mTLS required for MVP |

---

## Questions? Troubleshooting Flow

**"Deployment A failed, what do I check?"**
1. What phase was running when it failed? (see phase number in error)
2. Is it a Terraform error or a Kubernetes error? (check logs)
3. Is it a missing prerequisite? (see "Depends on" column for that phase)
4. Does it match one of the "Top 10 Things That Break"? (use search)
5. Check state: `terraform show` and `kubectl get all -A` to see what actually exists

**"Can I skip a phase?"**
- No. Each phase depends on the previous. Skipping creates a cascade of failures.

**"Can I apply multiple projects in parallel?"**
- Only if they don't share state. Safe parallels: (network + base-infra phase 1) in separate processes. Not safe: foundation + base-infra phase 2 (they read each other's outputs).

**"How long does this really take?"**
it has taken a lot of time of dev due to different issues we ran into. Will create a standalone infra to confirm this.
