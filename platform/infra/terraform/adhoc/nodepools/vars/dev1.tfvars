env    = "dev1"
region = "ap-south-1"

cluster_access = {
  cluster_name = "mum-eks-negd-k8s-prod"
  role_arn     = null
  profile      = null
  endpoint     = null
  ca_cert      = null
}

node_iam_role_name  = "mum-eks-negd-k8s-prod-system-node-role"
discovery_tag_value = "mum-eks-negd-k8s-prod"
interruption_queue  = "Karpenter-mum-eks-negd-k8s-prod"

# GPU pool = NVIDIA L4 (g6 family). PARKED: not needed for ~1 week.
# TODO(gpu): confirm GPU-accelerated AL2023 AMI alias before any GPU apply;
# owner must install nvidia-device-plugin first. general pool is ready now.
gpu_ami_alias         = "al2023@latest"
gpu_instance_families = ["g6"]
