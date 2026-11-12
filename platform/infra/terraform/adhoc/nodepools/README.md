# adhoc/nodepools

> **Superseded by `terraform/modules/eks-nodepools`.** That module is the node-pool implementation
> for clusters this programme owns. This directory is retained as-is because it holds live state for
> `mum-eks-negd-k8s-prod` in account `000000000000`, a cluster owned by `cactuscommunications/labs-k8s`
> and out of scope for this repo (RFPB-205, spec section 7). Migrating this cluster onto the new
> module is a separate, not-yet-scheduled ticket — no `.tf` file here changes as part of that work.

Provisions Karpenter `NodePool` (karpenter.sh/v1) + `EC2NodeClass` (karpenter.k8s.aws/v1) custom resources on the externally-managed EKS cluster via `kubernetes_manifest`.

## Why

Karpenter itself is installed and owned by the cluster owner (dev1 `mum-eks-negd-k8s-prod`: helm release `karpenter` v1.14.0 in `kube-system`). This project owns ONLY the node pool CRs — general (c/m/r, on-demand+spot) and GPU (g6 / NVIDIA L4, on-demand, tainted `nvidia.com/gpu=present:NoSchedule`). It reuses the existing node IAM role and discovers subnets/SGs via the `karpenter.sh/discovery` tag.

Fallback ownership: apply only if the owner/NeGD does not create pools themselves.

## Usage

```bash
cd terraform/adhoc/nodepools
aws2-wrap --profile hubble-dev terraform init -backend-config=backends/dev1.tfbackend
terraform workspace select dev1 || terraform workspace new dev1
aws2-wrap --profile hubble-dev terraform plan -var-file=vars/base.tfvars -var-file=vars/dev1.tfvars
```

`kubernetes_manifest` requires cluster API access AT PLAN TIME (CRDs must be reachable).

## GPU status (PARKED)

The GPU pool is scaffolded but not exercised (~1 week). Before any GPU apply: confirm the GPU-accelerated AL2023 AMI alias (`gpu_ami_alias`) and ensure the owner has installed `nvidia-device-plugin` (required for GPU pods to schedule). The general pool is ready now.

## Inputs / Outputs

- Key inputs: `cluster_access`, `node_iam_role_name`, `discovery_tag_value`, `interruption_queue`, `general_ami_alias`, `gpu_ami_alias`, `general_instance_categories`, `gpu_instance_families`.
- Outputs: `general_nodepool_name`, `gpu_nodepool_name`.
