output "app_instance_id" {
  description = "ID of the EC2 instance running the application."
  value       = one(module.ec2_web_service[*].instance_id)
}

output "app_public_ip" {
  description = "Public IPv4 address of the application instance."
  value       = one(module.ec2_web_service[*].public_ip)
}

output "ecr_repository_url" {
  description = "URL of the application ECR repository."
  value       = aws_ecr_repository.app.repository_url
}

output "ecr_repository_arn" {
  description = "ARN of the application ECR repository."
  value       = aws_ecr_repository.app.arn
}

output "vpc_id" {
  description = "ID of the application VPC."
  value       = aws_vpc.app.id
}

output "public_subnet_id" {
  description = "ID of the application's public subnet."
  value       = aws_subnet.public.id
}

output "github_actions_role_arn" {
  description = "IAM role ARN assumed by the GitHub Actions deployment workflow."
  value       = aws_iam_role.github_actions.arn
}