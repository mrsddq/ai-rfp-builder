# Common variables across all environments
entity  = "ai-solutions"
project = "rfp-builder"
owner   = "meity-mlops-team"

tags = {
  component  = "cicd"
  terraform  = "true"
  repository = "negd-rfpb-mlops-infra"
}

# Jenkins chart version (latest stable from https://charts.jenkins.io)
jenkins_chart_version = "5.9.54"

# Persistence size (smaller than rndops 200Gi; dev1 needs less)
jenkins_persistence_size = "8Gi"
