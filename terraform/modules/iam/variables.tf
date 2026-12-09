variable "project" {
  description = "Project name, used in resource names"
  type        = string
}

variable "environment" {
  description = "Environment name, used in resource names"
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository the instance may pull from"
  type        = string
}

variable "log_group_arn" {
  description = "ARN of the CloudWatch log group the instance may write to"
  type        = string
}