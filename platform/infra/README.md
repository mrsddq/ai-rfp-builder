# NeGD RFP Builder — MLOps Infrastructure

This repository holds the Infrastructure-as-Code and MLOps tooling that runs the
**MeitY RFP Builder** — an AI platform that helps government departments author
tender/RFP documents. Everything here provisions and operates that platform on
AWS, entirely within India.

Because the platform serves a government use case, two constraints shape every
decision in this repo:

- **Data stays in India.** All compute and storage lives in AWS `ap-south-1`
  (Mumbai, primary) and `ap-south-2` (Hyderabad, disaster recovery). No data
  leaves the country.
- **No external AI APIs.** Every model is self-hosted (vLLM on KServe). We do not
  call OpenAI, Anthropic, or any third-party inference endpoint.

> **Who should read what:** This README is for **people** — new engineers,
> reviewers, and operators who need to understand *what this repo is and how to
> use it*. If you are an AI coding agent, read [`CLAUDE.md`](./CLAUDE.md) instead —
> it carries the exact conventions, tags, and command contracts you must follow.

## What's inside

The platform is built from these pieces (provisioned and configured by this repo):

- **Kubernetes (EKS 1.29+)** with Karpenter for autoscaling and GPU nodes for inference.
- **Self-hosted inference** — Qwen3-32B, Mistral Small 3, and BGE-M3 embeddings,
  served through vLLM + KServe.
- **Data layer** — PostgreSQL (RDS), Qdrant (vectors), OpenSearch (search),
  Valkey (cache).
- **MLOps** — MLflow (registry/tracking), LangFuse (LLM observability),
  EvidentlyAI (drift), Temporal (workflows).
- **Platform services** — APISIX (gateway), Keycloak (auth / NIC SSO),
  Prometheus + Grafana + Loki (observability), Falco + OPA + Kyverno (security).
- **Secrets management** — Secrets are stored in AWS Secrets Manager and
  synchronized to Kubernetes via the External Secrets Operator, which authenticates
  using IRSA with a per-environment IAM role.

## Repository layout

Each top-level directory owns one concern. The split exists so infra, application
config, automation, and operational docs can evolve — and be reviewed —
independently.

| Directory     | What lives here & why it's separate                                         |
|---------------|-----------------------------------------------------------------------------|
| `terraform/`  | Cloud resources (VPC, EKS, RDS, IAM, …) as reusable modules + per-env configs. The single source of truth for anything AWS-provisioned. |
| `helm/`       | Helm charts + `helmfile` for the in-cluster releases, with per-env values. Kept apart from Terraform because release lifecycle differs from infra lifecycle. |
| `k8s/`        | Raw cluster manifests that aren't Helm releases — namespaces, network policies, RBAC, storage classes, priority classes. |
| `python/`     | MLOps tooling (drift detection, model registry, guardrails, PII scrubbing) as an installable package with its own tests. |
| `scripts/`    | Bash operational runbooks-as-code — bootstrap, deploy, backup, security, maintenance. |
| `cicd/`       | Jenkins pipelines, Dockerfiles, and quality gates (Trivy, Semgrep, Gitleaks). |
| `monitoring/` | Prometheus alerts, recording rules, Grafana dashboards, and SLO definitions. |
| `policies/`   | Cluster policy-as-code — Kyverno policies and OPA/Rego rules.               |
| `configs/`    | Static service configuration (APISIX routes, Keycloak realms, dashboards, …).|
| `data/`       | Data schemas and seed data for the ML data lifecycle.                       |
| `dr/`         | Disaster-recovery runbooks, failover automation, and DR validation tests.   |
| `docs/`       | Human docs — architecture, ADRs, onboarding, and operational runbooks.      |
| `tests/`      | Cross-cutting integration, load, chaos, and security test suites.           |

## Getting started

**New to this repo?** Start with [`INFRA-DEPLOYMENT-CHECKLIST.md`](./docs/runbooks/INFRA-DEPLOYMENT-CHECKLIST.md) — it walks you through setting up a complete environment from scratch, phase by phase, with all gotchas and troubleshooting built in. Written for both technical and semi-technical stakeholders.

Everything is driven through the `Makefile`, which wraps Terraform, Helm, and the
operational scripts so you don't have to remember the underlying commands. Every
infra/deploy target takes an `ENV` (default `dev`).

```bash
make help                   # list all available targets

# Provision / update cloud infrastructure
make init  ENV=dev          # terraform init for the environment
make plan  ENV=dev          # preview changes
make apply ENV=dev          # apply the planned changes

# Deploy the platform onto the cluster
make deploy-core   ENV=dev  # install core Helm charts (infra → net → data → obs)
make deploy-models ENV=dev  # roll out the inference models via KServe

# Operate & verify
make validate ENV=dev       # run health checks
make backup   ENV=prod      # trigger a Velero backup
make security-scan ENV=dev  # secret + Trivy vulnerability scan

# Local quality checks (no ENV needed)
make lint                   # ruff + terraform fmt
make test                   # pytest for the python/ package
```

`make destroy ENV=<env>` tears an environment down and will interactively ask you
to type the environment name to confirm — use with care.

## Environments

| Environment | Region       | GPU capacity   | Purpose                      |
|-------------|--------------|----------------|------------------------------|
| `dev`       | `ap-south-1` | 1× g5.xlarge   | Day-to-day development       |
| `uat`       | `ap-south-1` | 2× g5.2xlarge  | User acceptance testing      |
| `prod`      | `ap-south-1` | Full fleet     | Production                   |
| `dr`        | `ap-south-2` | Cold standby   | Disaster recovery (failover) |

## Before you commit

This repo ships a [`pre-commit`](https://pre-commit.com) config that blocks
secrets, private keys, and AWS credentials from ever being committed — using the
same Gitleaks engine the CI pipeline runs. Install it once per clone:

```bash
pip install pre-commit      # or: brew install pre-commit
pre-commit install
pre-commit run --all-files  # optional: scan the whole repo now
```

## Compliance

- **DPDPA 2023** — all data processed and stored within India.
- **MeitY-empanelled CSP** — AWS India regions only; region-deny SCPs are enforced
  at the AWS Organizations level.
- **Self-hosted inference** — no prompt or document data is sent to external AI
  providers.
