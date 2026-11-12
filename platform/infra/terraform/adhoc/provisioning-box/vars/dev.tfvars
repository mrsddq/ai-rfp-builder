# Provisioning Box Configuration for Development

region              = "ap-south-1"
vpc_cidr            = "10.75.0.0/16"
env                 = "dev"

# Instance configuration
instance_type       = "m6i.xlarge"           # meets minimum 4GB requirement, suitable for provisioning
root_volume_size_gb = 120                    # as specified
root_volume_type    = "gp3"

# Ubuntu version for provisioning tools
ubuntu_version      = "22.04"

# Owner information - CUSTOMIZE THIS FOR YOUR USER
owner               = "owner@example.com"  # Change to your email
owner_username      = "ravish"                          # Change to your username

# Entity and project tagging
entity              = "ai-solutions"
project             = "negd-rfpb"

# Software versions
vault_version       = "1.17.0"
terraform_version   = "1.11.0"

# Additional tags for provisioning box identification
# Note: IAM tags allow only: [\p{L}\p{Z}\p{N}_.:/=+\-@]*
additional_tags = {
  Purpose     = "Infrastructure Provisioning"
  Component   = "NeGD Provisioning"
  Capability  = "Terraform Vault Git"
}
