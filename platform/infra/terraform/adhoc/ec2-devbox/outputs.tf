output "instance_id" {
  description = "EC2 instance ID"
  value       = aws_instance.devbox.id
}

output "private_ip" {
  description = "Private IP address of the instance"
  value       = aws_instance.devbox.private_ip
}

output "iam_role_arn" {
  description = "IAM role ARN attached to the instance"
  value       = aws_iam_role.devbox.arn
}

output "ssm_start_session_command" {
  description = "Command to start SSM session"
  value       = "aws ssm start-session --target ${aws_instance.devbox.id} --profile hubble-dev --region ${var.region}"
}
