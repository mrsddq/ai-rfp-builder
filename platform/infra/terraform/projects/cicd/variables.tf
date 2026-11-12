variable "entity" {
  description = "Entity name"
  type        = string
  default     = "ai-solutions"
}

variable "project" {
  description = "Project name"
  type        = string
  default     = "rfp-builder"
}

variable "env" {
  description = "Environment name"
  type        = string
  validation {
    condition     = can(regex("^(dev|dev1|uat|prod|dr)$", var.env))
    error_message = "Environment must be one of: dev, dev1, uat, prod, dr"
  }
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "owner" {
  description = "Owner tag value"
  type        = string
  default     = "meity-mlops-team"
}

variable "cluster_name" {
  description = "EKS cluster name"
  type        = string
}

variable "jenkins_chart_version" {
  description = "Jenkins Helm chart version"
  type        = string
  default     = "5.9.54"
}

variable "jenkins_persistence_size" {
  description = "Jenkins persistence volume size"
  type        = string
  default     = "8Gi"
}

# Public-registry images pinned by tag (no floating :latest). Mirroring these
# into a project ECR repo is a deferred follow-up ticket -- there is no Jenkins
# ECR repo today. policies/kyverno/restrict-registries.yaml will require ECR
# once it is applied, but it is not applied today, so public registries are
# acceptable for now.
variable "jenkins_images" {
  description = "Controller, inbound agent and JCasC reload sidecar images, pinned by tag"
  type = object({
    controller = object({
      registry   = string
      repository = string
      tag        = string
    })
    agent = object({
      registry   = string
      repository = string
      tag        = string
    })
    sidecar = object({
      registry   = string
      repository = string
      tag        = string
    })
  })
  default = {
    controller = {
      registry   = "docker.io"
      repository = "jenkins/jenkins"
      tag        = "2.568.2-jdk21"
    }
    agent = {
      registry   = "docker.io"
      repository = "jenkins/inbound-agent"
      tag        = "3391.va_37fa_a_305d6d-1-jdk21"
    }
    sidecar = {
      registry   = "docker.io"
      repository = "kiwigrid/k8s-sidecar"
      tag        = "2.10.1"
    }
  }
}

# Baseline plugin set pinned to the versions already resolved against the running
# core, so a restart can never resolve an incompatible "latest" plugin. Operators
# may still install extra plugins from the UI -- controller.overwritePlugins stays
# false, so those survive restarts. This list is only the baseline.
variable "jenkins_plugins" {
  description = "Baseline Jenkins plugins pinned as name:version"
  type        = list(string)
  default = [
    "kubernetes:4547.v52f3080db_8cd",
    "workflow-aggregator:608.v67378e9d3db_1",
    "git:5.10.1",
    "configuration-as-code:2117.vc05a_0b_e6b_f4e",
    "credentials:1511.v2e3cb_0008ef0",
    "credentials-binding:728.v902a_273b_8947",
    "kubernetes-credentials-provider:1.315.v92008589c044",
    # RFPB-89 finding #3: backs the `jobs:` JCasC root key used in jcasc.tf to
    # register the rfpb-infra-pipeline seed job. Version pinned against the
    # controller's core (2.568.2-jdk21) at time of writing -- confirm against
    # the Jenkins Update Center before applying if that core version changes.
    "job-dsl:1.90",
  ]
  # Catch a malformed pin at plan time. Without this, a missing ":version" or a
  # stray space only surfaces as the controller failing to resolve the plugin
  # during Helm install -- much later, and much harder to attribute.
  validation {
    condition     = alltrue([for p in var.jenkins_plugins : can(regex("^[a-zA-Z0-9._-]+:[a-zA-Z0-9._-]+$", p))])
    error_message = "Each entry in jenkins_plugins must be pinned as name:version (no spaces, no bare plugin names)."
  }
}

# Sizing tiers for the Kubernetes cloud agent pod templates, rendered by jcasc.tf.
# Keyed by pod-template name so uat/prod can become a sized replica of dev1 with
# no code change -- only a tfvars override.
variable "jenkins_agent_tiers" {
  description = "Kubernetes cloud agent pod template sizing tiers, keyed by pod-template name"
  type = map(object({
    label          = string
    idle_minutes   = number
    instance_cap   = number
    request_cpu    = string
    request_memory = string
    limit_cpu      = string
    limit_memory   = string
  }))
  default = {
    "small-agent" = {
      label          = "small"
      idle_minutes   = 5
      instance_cap   = 10
      request_cpu    = "500m"
      request_memory = "1Gi"
      limit_cpu      = "1"
      limit_memory   = "2Gi"
    }
    "medium-agent" = {
      label          = "medium"
      idle_minutes   = 5
      instance_cap   = 10
      request_cpu    = "1"
      request_memory = "2Gi"
      limit_cpu      = "2"
      limit_memory   = "4Gi"
    }
    "large-agent" = {
      label          = "large"
      idle_minutes   = 5
      instance_cap   = 5
      request_cpu    = "2"
      request_memory = "4Gi"
      limit_cpu      = "4"
      limit_memory   = "8Gi"
    }
  }
}

variable "assume_role_arn" {
  description = "Optional IAM role ARN to assume for Terraform execution (phase 2)"
  type        = string
  default     = null
  validation {
    condition     = var.assume_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::\\d{12}:role/.+$", var.assume_role_arn))
    error_message = "assume_role_arn must be null or an IAM role ARN, e.g. arn:aws:iam::000000000000:role/TerraformExecutionRole"
  }
}

variable "assume_role_session_name" {
  description = "Session name for assumed role"
  type        = string
  default     = "terraform-cicd"
  validation {
    condition     = can(regex("^[\\w+=,.@-]{2,64}$", var.assume_role_session_name))
    error_message = "assume_role_session_name must be 2-64 characters from the set [A-Za-z0-9_+=,.@-]"
  }
}

variable "kubectl_role_arn" {
  description = "Optional IAM role ARN to use for kubectl/helm authentication (phase 2)"
  type        = string
  default     = null
  validation {
    condition     = var.kubectl_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::\\d{12}:role/.+$", var.kubectl_role_arn))
    error_message = "kubectl_role_arn must be null or an IAM role ARN"
  }
}

variable "kubectl_profile" {
  description = "Optional AWS profile for kubectl/helm authentication"
  type        = string
  default     = null
}

variable "foundation_state_bucket" {
  description = "S3 bucket where the foundation project's state is stored"
  type        = string
  default     = "negd-tf-infra-state-prod"
}

variable "foundation_state_region" {
  description = "AWS region for the foundation project's state bucket"
  type        = string
  default     = "us-east-1"
}

variable "foundation_state_key_prefix" {
  description = "Workspace key prefix for the foundation project's state"
  type        = string
  default     = "aws/000000000000/ap-south-1/aisolutions/rfp-builder-foundation"
}

variable "foundation_assume_role_arn" {
  description = "Optional cross-account IAM role ARN to assume when reading foundation state (phase 3)"
  type        = string
  default     = null
  validation {
    condition     = var.foundation_assume_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::\\d{12}:role/.+$", var.foundation_assume_role_arn))
    error_message = "foundation_assume_role_arn must be null or an IAM role ARN"
  }
}

variable "use_foundation_irsa" {
  description = "Source the Jenkins controller/agent AWS role from foundation's OIDC IRSA roles (env=dev1, unchanged). False sources a single role from base-infra's JenkinsExecutionRole via EKS Pod Identity instead (RFPB-89, env=dev), where foundation is not deployed."
  type        = bool
  default     = true
}

variable "base_infra_state_bucket" {
  description = "S3 bucket where the base-infra project's state is stored"
  type        = string
  default     = "mum-s3-rfp-builder-dev"
}

variable "base_infra_state_region" {
  description = "AWS region for the base-infra project's state bucket"
  type        = string
  default     = "ap-south-1"
}

variable "base_infra_state_key_prefix" {
  description = "Workspace key prefix for the base-infra project's state"
  type        = string
  default     = "aws/terraform/000000000000/ap-south-1/rfp-builder-base-infra"
}

variable "create_platform_system_namespace" {
  description = "Create the platform-system namespace from this project. Only true where the platform project (its normal owner) has not been bootstrapped yet -- RFPB-89, env=dev. Leave false anywhere platform already owns the namespace (env=dev1), or a second owner fights Terraform for the same object."
  type        = bool
  default     = false
}

variable "use_external_secrets" {
  description = "Sync Jenkins admin credentials via the External Secrets Operator. False where external-secrets is not deployed yet -- RFPB-89, env=dev -- in which case a plain Kubernetes Secret is created instead."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Additional resource tags"
  type        = map(string)
  default     = {}
}

# RFPB-89 finding #3: the rfpb-infra-pipeline seed job (jcasc.tf) needs a real
# git remote to clone Jenkinsfile.infra from. No equivalent variable existed
# anywhere in this project before this ticket. Defaults to the GitHub `origin`
# remote (HTTPS, matching the credential type below) -- confirmed choice over
# the `negd` remote on openforge.gov.in.
variable "jenkins_infra_pipeline_repo_url" {
  description = "Git remote URL the rfpb-infra-pipeline seed job clones Jenkinsfile.infra from"
  type        = string
  default     = "https://github.com/cactuscommunications/negd-rfpb-mlops-infra.git"
}

# Reuses the credential ID Jenkinsfile.infra's own GIT_REPO_URL override path
# already references (cicd/jenkinsfiles/Jenkinsfile.infra, Checkout stage) --
# a GitHub PAT, matching jenkins_infra_pipeline_repo_url's HTTPS GitHub host.
# Jenkins UI-managed, not Terraform's to create (see
# helm_values/jenkins-values.yaml.tpl's ownership-split comment).
variable "jenkins_infra_pipeline_scm_credentials_id" {
  description = "Jenkins credentials ID used to clone jenkins_infra_pipeline_repo_url"
  type        = string
  default     = "github-token-negd-rfpb-infra"
}

variable "jenkins_infra_pipeline_git_branch" {
  description = "Branch the rfpb-infra-pipeline seed job tracks for Jenkinsfile.infra"
  type        = string
  default     = "main"
}
