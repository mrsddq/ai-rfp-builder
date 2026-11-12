# Provisioning Box Configuration for UAT

region              = "ap-south-1"
vpc_cidr            = "10.75.0.0/16"
env                 = "uat"

# Instance configuration (slightly larger for UAT workloads)
instance_type       = "m6i.2xlarge"
root_volume_size_gb = 150
root_volume_type    = "gp3"

# Ubuntu version for provisioning tools
ubuntu_version      = "22.04"

# Owner information - CUSTOMIZE FOR YOUR TEAM
owner               = "owner@example.com"
owner_username      = "provisioning"

# Entity and project tagging
entity              = "ai-solutions"
project             = "negd-rfpb"

# Software versions
vault_version       = "1.17.0"
terraform_version   = "1.11.0"

# Additional tags
additional_tags = {
  Purpose     = "Infrastructure Provisioning"
  Component   = "NeGD Provisioning"
  Capability  = "Terraform, Vault, Git"
  Tier        = "UAT"
}
