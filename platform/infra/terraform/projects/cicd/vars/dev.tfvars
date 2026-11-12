# Dev environment — NEGD AWS account 000000000000 (ap-south-1)
# Credentials: AWS profile negd-iam, a plain IAM user. Never wrap with aws2-wrap.
entity  = "negd"
project = "rfp-builder"
owner   = "meity-mlops-team"
env        = "dev"
aws_region = "ap-south-1"

# Bootstrap identity — TerraformExecutionRole
assume_role_arn = "arn:aws:iam::000000000000:role/TerraformExecutionRole"

# kubectl/helm authentication role (same as assume_role_arn for phase 2)
kubectl_role_arn = "arn:aws:iam::000000000000:role/TerraformExecutionRole"

# Target EKS cluster in account 000000000000
cluster_name = "mum-k8s-rfp-builder-dev"

# Jenkins deployment configuration for dev environment
jenkins_chart_version    = "5.9.54"
jenkins_persistence_size = "50Gi"

# Common tags (must match base-infra and network projects)
# entity, project, env are set via base.tfvars
# owner is set via base.tfvars

# RFPB-89: the platform project (normal owner of platform-system + external-secrets)
# is not bootstrapped for this account yet. Own the namespace and the Jenkins admin
# secret here provisionally; drop both once platform is deployed to dev.
create_platform_system_namespace = true
use_external_secrets             = false

# RFPB-89: foundation (jenkins_controller_role/jenkins_agent_role, OIDC IRSA) lives
# in account 000000000000 and is unreachable from this account. base-infra already
# created JenkinsExecutionRole here, authenticated via EKS Pod Identity instead.
use_foundation_irsa = false
