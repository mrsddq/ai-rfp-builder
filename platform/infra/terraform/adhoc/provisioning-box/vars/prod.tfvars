# Provisioning Box Configuration for Production
# NOTE: Treat provisioning box as critical infrastructure
# Consider HA setup with multiple instances, or keep in separate secure account

region              = "ap-south-1"
vpc_cidr            = "10.75.0.0/16"
env                 = "prod"

# Instance configuration (higher spec for prod stability)
instance_type       = "m7i.xlarge"           # m7i offers better performance than m6i
root_volume_size_gb = 150
root_volume_type    = "gp3"

# Ubuntu version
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
  Tier        = "Production"
  CriticalResources = "true"
}
