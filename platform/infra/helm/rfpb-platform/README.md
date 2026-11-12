# rfpb-platform Helm Chart

Helm chart for the NeGD RFP Builder platform services layer — deployments, services, and configurations for the five core microservices.

## Overview

This chart deploys:
- **API Service** — Main application backend (`api-deployment`, `api-service`)
- **Web Frontend** — User interface server (`web-deployment`, `web-service`)
- **Extraction Service** — Document extraction pipeline (`extraction-deployment`, `extraction-service`)
- **Retrieval Service** — Vector/semantic search service (`retrieval-deployment`, `retrieval-service`)
- **Ingestion Job** — Batch document ingestion worker (`ingestion-job`)

Plus shared resources:
- ConfigMap for environment variables
- ServiceAccount for pod authentication
- Helper templates for common patterns

## Chart Files

- `Chart.yaml` — Metadata, version, dependencies
- `values.yaml` — Default configuration
- `values-dev.yaml` — Development environment overrides
- `templates/` — 11 Kubernetes manifest templates

## Installation

Via Terraform (preferred):

```hcl
# terraform/projects/services/helm.tf
resource "helm_release" "rfpb_platform" {
  chart      = "${path.module}/../../helm/rfpb-platform"
  namespace  = kubernetes_namespace.app.metadata[0].name
  values     = [file("${path.module}/../../helm/values/${var.environment}/rfpb-platform.yaml")]
}
```

Via Helm CLI (manual):

```bash
helm install rfpb-platform ./helm/rfpb-platform \
  --namespace app \
  --values helm/values/dev/rfpb-platform.yaml
```

## Configuration

Override values via:
- `values.yaml` — Base defaults
- `values-dev.yaml` — Development environment
- Environment-specific overlays in `../values/{dev,uat,prod,dr}/`

Key overridable values:
- Image registry, tag, pull policy
- Replica counts per service
- Resource requests/limits
- Environment variables (via `configMap.data`)
- Service port mappings

## Provenance

**Consolidated to MLOps Infrastructure Repo** — Originally authored in [negd-rfpb-platform-RFPB-216](https://github.com/labsindia/negd-rfpb-platform-RFPB-216/); now single-sourced here in this repository for unified deployment orchestration. Application services code remains in the platform repository for independent build/release cycles.

## Related

- Terraform deployment: `terraform/projects/services/`
- MLflow/LangFuse charts: `helm/charts/{mlflow,langfuse}/`
- Namespace and RBAC: `k8s/namespaces/app.yaml`, `k8s/rbac/`
