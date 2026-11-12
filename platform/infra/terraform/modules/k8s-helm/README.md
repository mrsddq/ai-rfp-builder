# k8s-helm

Data-driven Helm release module (pure-k8s; declares only the `helm` provider).

## Why

Platform operators (external-secrets, cert-manager, nginx-ingress, kyverno, falco) are a set of Helm releases best expressed as tfvars data. A single `map(object)` drives `for_each`. Uses the helm provider 2.x `dynamic "set"` API (pinned `~> 2.17`) — not the 3.x flat form.

## Usage

```hcl
module "helm_releases" {
  source   = "../../modules/k8s-helm"
  releases = var.helm_releases
}
```

```hcl
# tfvars
helm_releases = {
  "cert-manager" = {
    chart      = "cert-manager"
    repository = "https://charts.jetstack.io"
    version    = "v1.21.1"
    namespace  = "platform-system"
    set        = { "crds.enabled" = "true" }
  }
}
```

## Inputs / Outputs

- `releases` — map of release name → `{ chart, repository, version, namespace, values, set, create_namespace, wait, timeout }`.
  - `wait` (default `true`) — set `false` for releases whose readiness depends on out-of-band infra (e.g. a LoadBalancer that needs an AWS LB Controller / correct subnet-SG tags) so the release does not fail on `context deadline exceeded`.
  - `timeout` (default `300`s) — Helm wait timeout in seconds.
- Outputs: `release_names`, `release_statuses`.
