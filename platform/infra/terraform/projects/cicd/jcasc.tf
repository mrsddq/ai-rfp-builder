# JCasC "kubernetes-cloud" configScript, generated with yamlencode() instead of
# hand-indented YAML.
#
# Why: the previous version of this document lived as 65 lines of manually
# indented YAML inside helm_values/jenkins-values.yaml.tpl, with the three
# agent pod templates (small/medium/large) hand-copied and only differing in
# sizing. yamlencode() removes the indentation-drift failure mode entirely and
# lets the three sizing tiers come from a single variable
# (var.jenkins_agent_tiers) instead of three near-identical copy/pasted
# blocks.
#
# IMPORTANT — JCasC replaces the whole `clouds:` object, on every boot AND on
# every hot-reload (see controller.sidecars.configAutoReload in the values
# template). Anything not declared in this document is not preserved: JCasC
# does not merge with, or layer on top of, whatever is already configured.
# That is exactly why the Kubernetes cloud and its agent pod templates are
# deliberately Terraform-owned (operators cannot hand-edit them and expect
# them to survive), while build-specific/ad-hoc pod templates belong in the
# Jenkinsfile's `podTemplate` step instead of here.
#
# Below the Kubernetes cloud, a second Terraform-owned object follows the
# same reasoning: the `rfpb-infra-pipeline` seed job (RFPB-89 finding #3),
# declared via the Job DSL plugin's `jobs:` JCasC root key so that
# Jenkinsfile.infra is actually registered as a job rather than just present
# on disk. See the comment on `jenkins_infra_pipeline_job_dsl` below for why
# this is a narrow, deliberate exception to "do not add jobs to JCasC".

locals {
  # Pinned inbound-agent image, composed from the images variable rather than
  # a floating ":latest" tag.
  jenkins_agent_image = "${var.jenkins_images.agent.registry}/${var.jenkins_images.agent.repository}:${var.jenkins_images.agent.tag}"

  # One pod template per sizing tier, keyed by pod-template name (small-agent,
  # medium-agent, large-agent). Field names mirror the Kubernetes-plugin JCasC
  # schema so this list can be dropped straight into `templates:` below.
  jenkins_agent_pod_templates = [
    for name, tier in var.jenkins_agent_tiers : {
      name           = name
      namespace      = local.namespace
      label          = tier.label
      nodeUsageMode  = "EXCLUSIVE"
      serviceAccount = "jenkins-agent"
      idleMinutes    = tier.idle_minutes
      instanceCap    = tier.instance_cap
      containers = [
        {
          name  = "jnlp"
          image = local.jenkins_agent_image
          # Deliberate change from the hand-written default of `true`: the
          # agent image is now pinned by tag (not `:latest`), so re-pulling
          # on every pod start only adds latency and registry calls.
          alwaysPullImage       = false
          workingDir            = "/home/jenkins/agent"
          resourceRequestCpu    = tier.request_cpu
          resourceRequestMemory = tier.request_memory
          resourceLimitCpu      = tier.limit_cpu
          resourceLimitMemory   = tier.limit_memory
        }
      ]
    }
  ]

  # Faithful reproduction of the hand-written kubernetes-cloud configScript --
  # every field it declared (serverUrl, jenkinsUrl, jenkinsTunnel,
  # containerCapStr, connectTimeout, readTimeout, retentionTimeout,
  # nodeUsageMode, serviceAccount, workingDir, and the namespace on both the
  # cloud and the templates) is preserved. Only the three changes called out
  # above (tier sizing/label/idleMinutes/instanceCap from a variable, pinned
  # jnlp image, alwaysPullImage flipped to false) are deliberate.
  #
  # Two cosmetic differences fall out of yamlencode() and are harmless: object
  # keys emit alphabetically rather than in hand-written order, and the
  # templates list comes out large/medium/small because map iteration is
  # key-sorted. The kubernetes plugin selects a template by its label, never by
  # position, and YAML mapping order carries no meaning.
  jcasc_kubernetes_cloud = yamlencode({
    jenkins = {
      clouds = [
        {
          kubernetes = {
            name             = "kubernetes"
            serverUrl        = "https://kubernetes.default"
            namespace        = local.namespace
            jenkinsUrl       = "http://jenkins.${local.namespace}.svc.cluster.local:8080"
            jenkinsTunnel    = "jenkins-agent.${local.namespace}.svc.cluster.local:50000"
            containerCapStr  = "20"
            connectTimeout   = 60
            readTimeout      = 60
            retentionTimeout = 5
            templates        = local.jenkins_agent_pod_templates
          }
        }
      ]
    }
  })

  # RFPB-89 finding #3: register cicd/jenkinsfiles/Jenkinsfile.infra as an
  # actual Jenkins job, via the Job DSL plugin's `jobs:` JCasC root key (the
  # only JCasC-native way to declare a job at all). This is a deliberate,
  # narrow exception to the "do not add jobs to JCasC" rule documented in
  # helm_values/jenkins-values.yaml.tpl: that rule protects *operator-owned*
  # jobs/views/credentials created ad hoc in the UI, which JCasC's
  # attribute-replacement semantics would otherwise wipe on every reload. This
  # job is the opposite - a single, infra-owned, version-controlled seed job,
  # the same ownership category as the Kubernetes cloud above. Job DSL only
  # creates/updates the job(s) its own script defines; it does not touch
  # unrelated (operator-created) jobs, so the two concerns don't collide.
  #
  # The job itself is a pipeline-from-SCM definition, not an embedded script:
  # the actual stages live in Jenkinsfile.infra and are Terraform's to own via
  # normal git history, not duplicated here. This DSL block only wires up
  # "which repo, which path, which parameters are visible before the first
  # run" - everything else is read fresh from SCM on every build.
  jenkins_infra_pipeline_job_dsl = <<-GROOVY
    pipelineJob('rfpb-infra-pipeline') {
      description('Terraform orchestration pipeline for negd-rfpb-mlops-infra (cicd/jenkinsfiles/Jenkinsfile.infra). Job definition is Terraform-owned via JCasC (terraform/projects/cicd/jcasc.tf) - changes made in the UI do not persist across a JCasC reload.')
      definition {
        cpsScm {
          scm {
            git {
              remote {
                url('${var.jenkins_infra_pipeline_repo_url}')
                credentials('${var.jenkins_infra_pipeline_scm_credentials_id}')
              }
              branch('*/${var.jenkins_infra_pipeline_git_branch}')
            }
          }
          scriptPath('cicd/jenkinsfiles/Jenkinsfile.infra')
        }
      }
      parameters {
        stringParam('PROJECT_TARGETS', 'network,base-infra,platform,data,services,audit', 'Comma-separated terraform/projects/* names. Valid: foundation, network, base-infra, cicd, platform, data, services, audit. Always applied in dependency order regardless of the order typed here.')
        choiceParam('ENVIRONMENT', ['dev', 'dev1', 'uat', 'prod'], 'Target environment / Terraform workspace.')
        choiceParam('ACTION', ['plan', 'apply', 'destroy'], 'plan: Validate+Plan only. apply: Plan, approve, apply. destroy: Plan a destroy, approve, apply it.')
        booleanParam('AUTO_APPROVE', false, 'Skip the manual Approval stage. Use sparingly - never for prod destroy.')
        stringParam('GIT_BRANCH', 'main', 'Branch to check out.')
        stringParam('GIT_REPO_URL', '', 'Override checkout URL for a private-repo clone. Leave blank to use the job configured SCM (checkout scm).')
      }
    }
  GROOVY

  jcasc_seed_jobs = yamlencode({
    jobs = [
      { script = local.jenkins_infra_pipeline_job_dsl }
    ]
  })
}
