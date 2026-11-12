/*
 * terraform/examples/eks-karpenter — reference wiring for RFPB-205 (spec section 4, plan phase 5).
 *
 * Composes eks-cluster, eks-karpenter and eks-nodepools into a single root purely to demonstrate
 * correct wiring between the three modules. There is no backend block anywhere in this directory
 * (versions.tf), so it cannot be applied against shared state — terraform/projects/base-infra
 * (RFPB-206) is the real, deployable consumer.
 *
 * eks_karpenter and eks_nodepools receive plain string values (local.cluster_name,
 * local.cluster_endpoint, module.eks_karpenter.node_iam_role_name), never a module reference to
 * eks_cluster — that is what N1/N2 mean by "standalone": swapping either for a literal to target an
 * existing cluster is a one-line change. See locals.tf's create_cluster ? ... : var.cluster_access
 * fallback and README.md's "point this at an existing cluster" section.
 */

module "eks_cluster" {
  source = "../../modules/eks-cluster"

  entity          = var.entity
  project         = var.project
  env             = var.env
  region          = var.region
  name_prefix     = var.name_prefix
  additional_tags = var.additional_tags
  owner           = var.owner

  create_cluster     = var.create_cluster
  kubernetes_version = var.kubernetes_version

  vpc_id     = var.vpc_id
  subnet_ids = var.subnet_ids

  endpoint_public_access       = var.endpoint_public_access
  endpoint_private_access      = var.endpoint_private_access
  endpoint_public_access_cidrs = var.endpoint_public_access_cidrs

  addons         = var.addons
  access_entries = var.access_entries

  system_node_group = var.system_node_group

  karpenter_discovery_subnet_ids = var.karpenter_discovery_subnet_ids
  internal_elb_subnet_ids        = var.internal_elb_subnet_ids
  public_elb_subnet_ids          = var.public_elb_subnet_ids

  cloudwatch_log_group_retention_in_days = var.cloudwatch_log_group_retention_in_days

  create_node_security_group = var.create_node_security_group

  permissions_boundary_arn = var.permissions_boundary_arn
}

# Standalone (N2): cluster_name and cluster_endpoint are plain strings, never a module.eks_cluster
# reference. local.cluster_name / local.cluster_endpoint already resolve to var.cluster_access when
# create_cluster = false, so this module block does not change between the two topologies.
module "eks_karpenter" {
  source = "../../modules/eks-karpenter"

  entity  = var.entity
  project = var.project
  env     = var.env
  region  = var.region
  owner   = var.owner

  create = var.create_karpenter

  cluster_name     = local.cluster_name
  cluster_endpoint = local.cluster_endpoint

  permissions_boundary_arn = var.permissions_boundary_arn
  isolated_vpc             = var.isolated_vpc
  replicas                 = var.karpenter_replicas

  depends_on = [module.eks_cluster]
}

# Standalone (N1): every input is a plain value — cluster_name and node_iam_role_name are strings,
# discovery_tag_value is a string. node_iam_role_name is eks_karpenter's own output (the Karpenter
# NODE role), never eks_cluster's system-node-group role.
module "eks_nodepools" {
  source = "../../modules/eks-nodepools"

  create = var.create_nodepools

  cluster_name        = local.cluster_name
  node_iam_role_name  = module.eks_karpenter.node_iam_role_name
  discovery_tag_value = module.eks_cluster.discovery_tag_value
  nodepools           = var.nodepools

  depends_on = [module.eks_karpenter]
}
