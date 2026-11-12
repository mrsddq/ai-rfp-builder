# Recovered RFP platform source

This directory contains source recovered from the owner-supplied `rfp_archive.zip` on 13 November 2026. It preserves the application and infrastructure boundaries without changing the runnable root Flask app.

## Component status

| Component | Available source | Practical limit |
| --- | --- | --- |
| `apps/web` | React/Vite UI and eight procurement stages | Demo draft content; later steps have incomplete validation. It is not connected end to end to the local Flask app. |
| `services/api` | FastAPI routes, SQLAlchemy models, Alembic migrations, S3 uploads and asynchronous job integration | `app/services/ai_client.py` returns static mock suggestions. Runtime needs PostgreSQL, object storage and other configured dependencies. |
| `services/extraction` | Original short README only | Extraction implementation is unavailable. |
| `infra` | Terraform modules, partial project roots, Helm templates, Kubernetes manifests, Jenkins pipelines, policies and runbooks | Several files are empty scaffolds. Environment names and cluster names disagree in places. This is not an apply-ready deployment. |
| Retrieval / ingestion / consolidated service | No complete implementation recovered | The handover describes newer services that are absent from the readable archive. |

## Read the frontend locally

Use Node 24 and the committed lockfile:

```powershell
cd platform/apps/web
npm ci
npm run build
npm test -- --run
npm run dev -- --host 127.0.0.1
```

The frontend is a recovered workflow UI, not evidence that generation, persistence, authorization, or compliance works across the full platform. Use synthetic inputs when exploring it. The root [README](../README.md) gives the working local prototype command.

The supplied dependency file had an unavailable testing package and a React peer-version conflict. The imported version aligns React Testing Library and Vitest with React 19/Vite 8, regenerates the lockfile, and replaces shallow render checks with route and required-field checks. The build still reports a large bundle, including the supplied icon/font assets; performance optimization remains necessary before hosting this UI.

## Source provenance

Archive SHA-256: `3732bc02f4b5af1f7bd75bc9b20aaba89af1bc0b3193ddcf4f576dfed6a23094`.

The ZIP has no readable central directory and ends inside a Terraform AWS provider binary. Local ZIP headers permitted recovery of complete entries before that boundary. Each imported entry passed length and CRC checks. [source-manifest.json](source-manifest.json) records original archive paths, source hashes and import hashes. Those import hashes describe the initial sanitized import; subsequent tracked fixes are recorded in Git.

Excluded: Git internals, virtual environments, dependency caches, provider binaries, state/plan files, real environment files, private keys, archive copies, agent instructions and local output. AWS account identifiers and personal email addresses were replaced with example values. Contributor display names were mapped to Laraib Ahmad Siddiqui at the owner's instruction. The original archive remains unchanged outside this repository. A detected embedded credential example was replaced with an environment-variable reference before publication.

## How to use the infrastructure

Read and reconcile it before executing anything. Some supplied runbooks contain historical runtime fixes and commands; their presence does not authorize executing those commands. No Terraform apply/destroy, cluster change, secret retrieval or cloud deployment was performed for this import.

Before a sandbox deployment, recover missing project roots and implementations, reconcile account/environment/Region mapping, replace placeholder credentials, review identity and network policies, inspect a complete plan, and prove data recovery. Treat older model charts and later handover model names as different revisions. The source does not establish current GPU availability, production scale, or live service health.

See [architecture](../docs/ARCHITECTURE.md), [operations](../docs/OPERATIONS.md) and the [interview guide](../docs/interview/DevOps_MLOps_End_to_End_Interview_Guide.md) for the intended design and evidence boundaries.
