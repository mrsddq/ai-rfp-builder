# k8s-namespace

Data-driven Kubernetes namespace module. Pure-k8s (no AWS naming factory, no AWS provider) so it is portable across the externally-managed clusters this project targets.

## Why

Namespaces, their labels (pod-security levels, `app.kubernetes.io/*`) and annotations vary per environment. This module takes a single `map(object)` so the full set is declared as data in tfvars and iterated with `for_each` — no inline HCL per namespace.

## Usage

```hcl
module "namespaces" {
  source     = "../../modules/k8s-namespace"
  namespaces = var.namespaces
}
```

```hcl
# tfvars
namespaces = {
  "platform-system" = {
    labels      = { "pod-security.kubernetes.io/enforce" = "privileged" }
    annotations = { "platform.meity.gov.in/team" = "platform-engineering" }
  }
}
```

## Inputs / Outputs

- `namespaces` — map of namespace name → `{ labels, annotations }` (both optional).
- `namespace_names` — list of created namespace names.
