# Generate random password for Jenkins admin
resource "random_password" "jenkins_admin" {
  length  = 24
  special = true
}

# Secrets Manager secret for Jenkins admin credentials
# NOTE: Using default encryption (not custom KMS) to avoid known bug where
# external-secrets IRSA policy condition checks entity="mlops" but KMS keys
# are tagged with entity="ai-solutions", causing decrypt failures.
resource "aws_secretsmanager_secret" "jenkins_admin" {
  name                    = "mum-secrets-${var.env}-rfp-builder-jenkins-admin"
  description             = "Jenkins admin credentials for ${var.env} environment"
  recovery_window_in_days = 7

  tags = merge(local.common_tags, {
    service = "jenkins"
  })
}

resource "aws_secretsmanager_secret_version" "jenkins_admin" {
  secret_id = aws_secretsmanager_secret.jenkins_admin.id
  secret_string = jsonencode({
    jenkins-admin-user     = "admin"
    jenkins-admin-password = random_password.jenkins_admin.result
  })
}
