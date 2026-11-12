# k8s-storage-class

Data-driven Kubernetes `StorageClass` module (pure-k8s, portable).

## Why

Storage tiers (default gp3, GPU-node local-nvme) and their parameters differ per cluster. A single `map(object)` keeps them as tfvars data. `is_default` automatically sets the `storageclass.kubernetes.io/is-default-class` annotation.

## Usage

```hcl
module "storage_classes" {
  source          = "../../modules/k8s-storage-class"
  storage_classes = var.storage_classes
}
```

```hcl
# tfvars
storage_classes = {
  "gp3" = {
    provisioner = "ebs.csi.aws.com"
    is_default  = true
    parameters  = { type = "gp3", encrypted = "true" }
  }
}
```

## Inputs / Outputs

- `storage_classes` — map of SC name → `{ provisioner, parameters, reclaim_policy, volume_binding_mode, is_default, allow_volume_expansion, mount_options, labels, annotations }`.
- `storage_class_names` — list of created storage class names.
