# ============================================================================
# Karpenter EC2NodeClasses + NodePools (CRs only; Karpenter itself is
# owner-managed on the cluster). CRDs: karpenter.k8s.aws/v1, karpenter.sh/v1.
# ============================================================================

resource "kubernetes_manifest" "general_nodeclass" {
  manifest = {
    apiVersion = "karpenter.k8s.aws/v1"
    kind       = "EC2NodeClass"
    metadata   = { name = "general" }
    spec = {
      role      = var.node_iam_role_name
      amiFamily = "AL2023"
      amiSelectorTerms = [
        { alias = var.general_ami_alias }
      ]
      subnetSelectorTerms = [
        { tags = { "karpenter.sh/discovery" = var.discovery_tag_value } }
      ]
      securityGroupSelectorTerms = [
        { tags = { "karpenter.sh/discovery" = var.discovery_tag_value } }
      ]
      tags = local.karpenter_instance_tags
    }
  }
}

resource "kubernetes_manifest" "gpu_nodeclass" {
  manifest = {
    apiVersion = "karpenter.k8s.aws/v1"
    kind       = "EC2NodeClass"
    metadata   = { name = "gpu" }
    spec = {
      role      = var.node_iam_role_name
      amiFamily = "AL2023"
      amiSelectorTerms = [
        { alias = var.gpu_ami_alias }
      ]
      subnetSelectorTerms = [
        { tags = { "karpenter.sh/discovery" = var.discovery_tag_value } }
      ]
      securityGroupSelectorTerms = [
        { tags = { "karpenter.sh/discovery" = var.discovery_tag_value } }
      ]
      tags = local.karpenter_instance_tags
    }
  }
}

resource "kubernetes_manifest" "general_nodepool" {
  manifest = {
    apiVersion = "karpenter.sh/v1"
    kind       = "NodePool"
    metadata   = { name = "general" }
    spec = {
      template = {
        spec = {
          nodeClassRef = {
            group = "karpenter.k8s.aws"
            kind  = "EC2NodeClass"
            name  = "general"
          }
          requirements = [
            {
              key      = "karpenter.k8s.aws/instance-category"
              operator = "In"
              values   = var.general_instance_categories
            },
            {
              key      = "kubernetes.io/arch"
              operator = "In"
              values   = ["amd64"]
            },
            {
              key      = "karpenter.sh/capacity-type"
              operator = "In"
              values   = ["on-demand", "spot"]
            },
          ]
        }
      }
      limits = { cpu = "1000" }
      disruption = {
        consolidationPolicy = "WhenEmptyOrUnderutilized"
        consolidateAfter    = "1m"
      }
    }
  }

  depends_on = [kubernetes_manifest.general_nodeclass]
}

resource "kubernetes_manifest" "gpu_nodepool" {
  manifest = {
    apiVersion = "karpenter.sh/v1"
    kind       = "NodePool"
    metadata   = { name = "gpu" }
    spec = {
      template = {
        metadata = {
          labels = { "nvidia.com/gpu" = "present" }
        }
        spec = {
          nodeClassRef = {
            group = "karpenter.k8s.aws"
            kind  = "EC2NodeClass"
            name  = "gpu"
          }
          taints = [
            {
              key    = "nvidia.com/gpu"
              value  = "present"
              effect = "NoSchedule"
            }
          ]
          requirements = [
            {
              key      = "karpenter.k8s.aws/instance-family"
              operator = "In"
              values   = var.gpu_instance_families
            },
            {
              key      = "kubernetes.io/arch"
              operator = "In"
              values   = ["amd64"]
            },
            {
              key      = "karpenter.sh/capacity-type"
              operator = "In"
              values   = ["on-demand"]
            },
          ]
        }
      }
      limits = { "nvidia.com/gpu" = "8" }
      disruption = {
        consolidationPolicy = "WhenEmpty"
        consolidateAfter    = "5m"
      }
    }
  }

  depends_on = [kubernetes_manifest.gpu_nodeclass]
}
