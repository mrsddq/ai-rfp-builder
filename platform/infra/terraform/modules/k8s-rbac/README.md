# k8s-rbac

Data-driven Kubernetes RBAC module: cluster roles, cluster role bindings, and namespace-scoped roles + bindings (pure-k8s, portable).

## Why

RBAC (devops/ml/viewer cluster roles, developer-deployer per-namespace role) is policy best expressed as data. Four `map(object)` inputs drive `for_each`. `role_name`/`role_binding_name` let the caller give the SAME `metadata.name` across many namespaces (via `for_each` at the project level with single-entry maps) while keeping unique map keys.

## Usage

```hcl
# Cluster-scoped
module "cluster_rbac" {
  source                = "../../modules/k8s-rbac"
  cluster_roles         = var.cluster_roles
  cluster_role_bindings = var.cluster_role_bindings
}

# Namespace-scoped, same name in each namespace
module "developer_rbac" {
  source            = "../../modules/k8s-rbac"
  for_each          = toset(local.developer_namespaces)
  role_name         = "developer-deployer-role"
  role_binding_name = "developer-deployer-binding"
  roles             = { "developer-deployer-role/${each.value}" = { namespace = each.value, rules = var.developer_role_rules } }
  role_bindings     = { "developer-deployer-binding/${each.value}" = { namespace = each.value, role_ref = "developer-deployer-role", subjects = [{ kind = "Group", name = "eks-developer-group" }] } }
}
```

## Inputs / Outputs

- `cluster_roles`, `cluster_role_bindings`, `roles`, `role_bindings` — maps of objects (all default `{}`).
- `role_name` / `role_binding_name` — optional `metadata.name` override for namespace-scoped resources.
- Outputs: `cluster_role_names`, `cluster_role_binding_names`, `role_names`, `role_binding_names`.
