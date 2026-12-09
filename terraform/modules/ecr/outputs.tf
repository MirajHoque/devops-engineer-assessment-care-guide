output "repository_url" {
  description = "URL used to push and pull images"
  value       = aws_ecr_repository.this.repository_url
}

output "repository_arn" {
  description = "ARN used to scope IAM pull permissions"
  value       = aws_ecr_repository.this.arn
}