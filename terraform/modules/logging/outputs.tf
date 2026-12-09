output "log_group_name" {
  description = "Name used by the Docker awslogs driver"
  value       = aws_cloudwatch_log_group.app.name
}

output "log_group_arn" {
  description = "ARN used to scope IAM log-write permissions"
  value       = aws_cloudwatch_log_group.app.arn
}