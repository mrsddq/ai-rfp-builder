locals {
  name = "rfpb-ml-devbox-${var.env}"

  tags = merge(
    {
      entity    = var.entity
      project   = var.project
      env       = var.env
      managedBy = "terraform"
      owner     = var.owner
    },
    var.additional_tags,
    {
      Name = local.name
    }
  )

  # Coherent defaults per compute profile
  profile_defaults = {
    gpu = {
      instance_type     = "g6.2xlarge"
      ami_ssm_parameter = "/aws/service/deeplearning/ami/x86_64/oss-nvidia-driver-gpu-pytorch-2.4-ubuntu-22.04/latest/ami-id"
      root_volume_size  = 300
    }
    cpu = {
      instance_type     = "m6i.2xlarge"
      ami_ssm_parameter = "/aws/service/canonical/ubuntu/server/22.04/stable/current/amd64/hvm/ebs-gp2/ami-id"
      root_volume_size  = 100
    }
  }

  effective_instance_type     = coalesce(var.instance_type, local.profile_defaults[var.compute_profile].instance_type)
  effective_ami_ssm_parameter = coalesce(var.ami_ssm_parameter, local.profile_defaults[var.compute_profile].ami_ssm_parameter)
  effective_root_volume_size  = coalesce(var.root_volume_size, local.profile_defaults[var.compute_profile].root_volume_size)

  # Select subnet: explicit override wins, else first private subnet (sorted)
  subnet_id = var.subnet_id != null ? var.subnet_id : sort(data.aws_subnets.private.ids)[2]
}
