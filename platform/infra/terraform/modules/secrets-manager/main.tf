resource "aws_secretsmanager_secret" "this" {
  name                    = local.name
  recovery_window_in_days = var.recovery_window_in_days

  tags = local.tags
}

resource "aws_secretsmanager_secret_version" "this" {
  count = var.secret_string != null ? 1 : 0

  secret_id     = aws_secretsmanager_secret.this.id
  secret_string = var.secret_string
}
