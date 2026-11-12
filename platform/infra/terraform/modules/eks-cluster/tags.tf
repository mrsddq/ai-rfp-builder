# aws_ec2_tag manages a single tag on a resource owned by ANOTHER Terraform state — exactly the
# case here: these subnets belong to projects/network's state, not this module's, and none of
# these tags exist on them today. No upstream module offers subnet tagging from a cluster module.
#
# There is deliberately no aws_ec2_tag for the node or cluster security groups: both are created by
# module.eks in THIS state, so tagging either through aws_ec2_tag would fight module.eks's own tags
# argument and produce a perpetual diff. The node security group's discovery tag is applied through
# upstream's node_security_group_tags input instead — see locals.tf and main.tf.

resource "aws_ec2_tag" "karpenter_subnet_discovery" {
  for_each = var.create_cluster ? toset(var.karpenter_discovery_subnet_ids) : toset([])

  resource_id = each.value
  key         = "karpenter.sh/discovery"
  value       = local.discovery_tag_value
}

resource "aws_ec2_tag" "internal_elb" {
  for_each = var.create_cluster ? toset(var.internal_elb_subnet_ids) : toset([])

  resource_id = each.value
  key         = "kubernetes.io/role/internal-elb"
  value       = "1"
}

resource "aws_ec2_tag" "public_elb" {
  for_each = var.create_cluster ? toset(var.public_elb_subnet_ids) : toset([])

  resource_id = each.value
  key         = "kubernetes.io/role/elb"
  value       = "1"
}
