# k8s-priority-class

Data-driven Kubernetes `PriorityClass` module (pure-k8s, portable).

## Why

Scheduling priority tiers (platform-critical > gpu-high > batch-low) are cluster-wide policy expressed as data. A `map(object)` keeps values, preemption policy and descriptions in tfvars.

## Usage

```hcl
module "priority_classes" {
  source           = "../../modules/k8s-priority-class"
  priority_classes = var.priority_classes
}
```

```hcl
# tfvars
priority_classes = {
  "gpu-high" = {
    value             = 750000
    preemption_policy = "PreemptLowerPriority"
    description       = "Production GPU inference"
  }
}
```

## Inputs / Outputs

- `priority_classes` — map of name → `{ value, global_default, preemption_policy, description, labels, annotations }`.
- `priority_class_names` — list of created priority class names.
