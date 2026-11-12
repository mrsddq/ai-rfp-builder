# Jenkins CICD Project

Terraform project for deploying Jenkins into the EKS `platform-system` namespace via Helm.

## Overview

- **Namespace**: `platform-system` (created by platform project; cluster-wide, NOT env-prefixed)
- **Authentication**: Local admin user with credentials in AWS Secrets Manager, delivered via External Secrets Operator
- **Exposure**: `ClusterIP` only (access via `kubectl port-forward`)
- **Jenkins Agents**: In-cluster Kubernetes pods (small/medium/large tiers)
- **Chart**: jenkins/jenkins version 5.9.54 (`var.jenkins_chart_version`)
- **Controller Image**: Pinned Docker Hub image `jenkins/jenkins:2.568.2-jdk21` (`var.jenkins_images`), not an upstream chart default. There is no Jenkins ECR repository today; mirroring these images into ECR is a deferred follow-up ticket.

## Prerequisites

1. Foundation project applied (provides IRSA roles for `jenkins-controller` and `jenkins-agent`)
2. Platform project applied (provides `platform-system` namespace + External Secrets Operator)
3. AWS SSO profile `hubble-dev` configured
4. Terraform 1.11+

## State Backend

- **Bucket**: `negd-tf-infra-state-prod` (us-east-1)
- **Key Prefix**: `aws/000000000000/ap-south-1/aisolutions/rfp-builder-cicd`
- **Workspace**: `dev1` (matches environment)
- **Locking**: S3-native (`use_lockfile=true`)

## Commands

### Initialize
```bash
cd terraform/projects/cicd
terraform init -backend-config=backends/dev1.tfbackend
terraform workspace select dev1 || terraform workspace new dev1
```

### Plan
```bash
terraform plan \
  -var-file=vars/base.tfvars \
  -var-file=vars/dev1.tfvars
```

### Apply
```bash
terraform apply \
  -var-file=vars/base.tfvars \
  -var-file=vars/dev1.tfvars
```

### Outputs
```bash
terraform output
```

## Access

### Port-forward to Jenkins
```bash
kubectl -n platform-system port-forward svc/jenkins 8080:8080
```
Then open http://localhost:8080 in your browser.

### Retrieve Admin Password
```bash
# From Terraform output (sensitive)
terraform output -raw jenkins_admin_password

# OR from Kubernetes secret
kubectl -n platform-system get secret jenkins-admin -o jsonpath='{.data.jenkins-admin-password}' | base64 -d
```

### Admin Username
`admin` (see ExternalSecret `jenkins-admin` or Terraform output)

## Architecture

### Components
- **Jenkins Controller**: Single replica, persistent EBS volume (gp3), IRSA for AWS API access
- **Jenkins Agents**: Ephemeral Kubernetes pods (3 tiers: small/medium/large), IRSA for deployment
- **Credentials**: Admin credentials in AWS Secrets Manager (`mum-secrets-dev1-rfp-builder-jenkins-admin`), synced to K8s via External Secrets Operator
- **SecretStore**: Namespaced SecretStore in `platform-system` using the `external-secrets` service account IRSA

### Config ownership split (RFPB-94)

JCasC (`configuration-as-code`) replaces every object it declares — on boot **and** on every
hot-reload. It does not merge with, or layer on top of, whatever is already configured. So the
rule driving this split is: **if the operator needs to change it, JCasC must not declare it.** One
junior developer owns this Jenkins alongside inference, Grafana and the rest of the stack —
day-to-day changes must not require a `terraform apply`.

| Layer | Owns | Where it lives |
|---|---|---|
| Terraform / JCasC | Helm chart version, controller + agent + sidecar images (pinned tags), baseline plugin set (pinned versions), security realm (local admin), the Kubernetes cloud and its three agent sizing tiers | `terraform/projects/cicd/` |
| Jenkins UI | jobs, folders, views, ad-hoc credentials, extra plugins, UI users | the `JENKINS_HOME` gp3 PVC |
| Jenkinsfile | build pods and their tooling containers | `cicd/jenkinsfiles/Jenkinsfile.*` |

Two invariants make that split hold — breaking either silently destroys operator work:

- **`controller.overwritePlugins: false`** — if flipped to `true`, every UI-installed plugin is
  deleted on each pod start. The values file sets this explicitly so nobody flips it by accident.
- **`JCasC.configScripts` declares only `system-settings` and `kubernetes-cloud`** (see `jcasc.tf`
  for how the latter is generated). Adding a `jobs:`, `views:` or `credentials:` key to JCasC means
  JCasC then owns that whole object and wipes UI-created entries on the next reload.

### JCasC Configuration
- **System Settings**: Local security realm (admin user), no signup
- **Kubernetes Cloud**: In-cluster pod templates (small/medium/large), namespace `platform-system`, rendered from `var.jenkins_agent_tiers` by `jcasc.tf`
- **Jobs, folders, views, ad-hoc credentials, extra plugins, UI users**: deliberately NOT in JCasC — see ownership table above

### Add a credential without `terraform apply`

The `kubernetes-credentials-provider` plugin (baseline, pinned in `var.jenkins_plugins`) surfaces
any Kubernetes Secret in `platform-system` labelled `jenkins.io/credentials-type` as a Jenkins
credential automatically — no restart, no JCasC entry, no `terraform apply`. This is what
`rbac.readSecrets: true` in the Helm values is for.

```bash
kubectl -n platform-system create secret generic ci-github-token \
  --type=Opaque \
  --from-literal=username="REPLACE_WITH_USERNAME" \
  --from-literal=password="REPLACE_WITH_TOKEN"

kubectl -n platform-system label secret ci-github-token \
  jenkins.io/credentials-type=usernamePassword

kubectl -n platform-system annotate secret ci-github-token \
  jenkins.io/credentials-description="GitHub token for app-repo checkout"
```

The credential shows up in Jenkins (Manage Jenkins → Credentials) within seconds — the
`kubernetes-credentials-provider` plugin watches Secrets directly, it does not go through the
JCasC reload sidecar.

### Declare a build pod (Jenkinsfile)

Agent tiers (`small`/`medium`/`large`, JCasC-owned) give a plain `jnlp` container only. Anything
that needs actual build tooling declares its own pod inline in the Jenkinsfile:

```groovy
agent {
  kubernetes {
    yaml '''
      spec:
        serviceAccountName: jenkins-agent
        containers:
          - name: node
            image: node:20-slim
            command: ["cat"]
            tty: true
            securityContext:
              runAsUser: 1000
              allowPrivilegeEscalation: false
    '''
  }
}
```

Tooling containers belong in the Jenkinsfile, not in JCasC or in a Terraform-rendered pod
template, because the `kubernetes` plugin's `ContainerTemplate` (used by the JCasC-owned agent
tiers above) has **no per-container `securityContext` field**. Anything that needs one — e.g.
rootless buildkit needing `seccompProfile`/`runAsUser` at the container level — can only come from
a raw pod-YAML merge, which is exactly what the Jenkinsfile's `yaml '''...'''` block gives you.

**Rootless buildkit is verified working on this cluster** (2026-09-02, dev1): a throwaway
`moby/buildkit:v0.32.2-rootless` pod with `--oci-worker-no-process-sandbox`,
`seccompProfile: Unconfined`, `appArmorProfile: Unconfined` and `runAsUser/runAsGroup: 1000`
reached Ready, reported a `linux/amd64` worker, and completed a real `COPY` build. Node AMI was
Amazon Linux 2023.12.20260727 on kubelet v1.36.2-eks. **No node-group sysctl was needed** —
`user.max_user_namespaces` did not have to be raised, unlike Bottlerocket. Because the cluster is
k8s 1.36, use the `securityContext.appArmorProfile` **field**; the pre-1.30
`container.apparmor.security.beta.kubernetes.io/<container>` annotation is obsolete here.

**Known gap (out of scope here):** `cicd/jenkinsfiles/Jenkinsfile.app` and
`cicd/jenkinsfiles/Jenkinsfile.model` currently reference `cicd/jenkins-agents/kaniko-agent.yaml`
and `cicd/jenkins-agents/gpu-agent.yaml` respectively via `yamlFile`, and neither file nor the
`cicd/jenkins-agents/` directory exists in the repo today. Fixing that belongs to a separate
ticket, not this one.

### Restart vs. hot-reload

- **Hot-reloads, no restart**: JCasC `configScripts` changes (`system-settings`,
  `kubernetes-cloud`). `controller.sidecars.configAutoReload` (a `kiwigrid/k8s-sidecar` container,
  enabled by default in chart 5.9.54 and set explicitly here) watches the JCasC ConfigMap and POSTs
  `/reload-configuration-as-code`. A malformed edit fails that reload call and leaves the running
  controller up — it does not crash-loop the pod.
  The **agent** image tag hot-reloads too, because it is baked into the `kubernetes-cloud`
  configScript (`jcasc.tf`) rather than into the controller pod spec.
- **Needs a restart** (controller pod recreated by Helm): chart version, the **controller** and
  **sidecar** image tags, and the baseline plugin list. These are literal controller pod-spec /
  init-container fields, so they only take effect on the next `helm upgrade` + pod recreation.

## Troubleshooting

### ExternalSecret not syncing
```bash
# Check ExternalSecret status
kubectl -n platform-system describe externalsecret jenkins-admin

# Check SecretStore
kubectl -n platform-system describe secretstore jenkins-secretstore

# Check external-secrets operator logs
kubectl -n platform-system logs -l app.kubernetes.io/name=external-secrets
```

### Jenkins pod not starting
```bash
# Check pod status
kubectl -n platform-system get pods -l app.kubernetes.io/name=jenkins

# Check pod logs
kubectl -n platform-system logs -l app.kubernetes.io/name=jenkins

# Check PVC
kubectl -n platform-system get pvc
```

### IRSA permissions
The foundation project creates two IRSA roles:
- `jenkins-controller`: Secrets Manager read access (for future plugins/integrations)
- `jenkins-agent`: S3/ECR access (for build artifacts and container image pulls)

## Notes

- This project uses the **same cluster** as platform/data/services projects (`mum-eks-negd-k8s-prod`)
- Default encryption on Secrets Manager (NO custom KMS key) avoids known bug where external-secrets IRSA policy checks `entity=mlops` but keys are tagged `entity=ai-solutions`
- Persistence is 8Gi in dev1 (smaller than rndops 200Gi; adjust for prod)
- NO Ingress/ALB/LoadBalancer in dev1 (add in uat/prod if needed)
