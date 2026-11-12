# Helm Charts

This directory contains Helm charts for deploying NeGD RFP Builder components on Kubernetes (EKS).

## Charts

- **rfpb-platform/** — Main application chart for the RFPB platform services (API, Web, Extraction, Retrieval, Ingestion)
  - Deployed via Terraform in `terraform/projects/services/`
  - Environment values: `values/*.yaml`
  - Template files: 11 Kubernetes resource definitions

## Usage

Deployment is fully managed through Terraform using the `helm_release` and `kubernetes_manifest` resources. See `terraform/projects/services/helm.tf` for current deployments.

To customize values per environment:
- Edit `rfpb-platform/values.yaml` (base)
- Override via environment-specific files in `values/{dev,uat,prod,dr}/` directories

## Documentation

For detailed chart internals, see [rfpb-platform/README.md](rfpb-platform/README.md).
