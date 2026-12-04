variable "name" {
  description = "Name used for resources belonging to this service."
  type        = string
}

variable "environment" {
  description = "Deployment environment, such as staging or production."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for the web service."
  type        = string
}

variable "vpc_id" {
  description = "VPC where the EC2 instance and security group will be created."
  type        = string
}

variable "subnet_id" {
  description = "Subnet where the EC2 instance will be launched."
  type        = string
}

variable "ecr_repository_arn" {
  description = "ARN of the ECR repository the instance may pull from."
  type        = string
}

variable "image_uri" {
  description = "Container image URI and immutable tag to deploy."
  type        = string
}

variable "allowed_http_cidrs" {
  description = "CIDR ranges allowed to reach the web service over HTTP."
  type        = list(string)
}

variable "app_port" {
  description = "Port the application listens on inside the container."
  type        = number
  default     = 8000
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention period."
  type        = number
  default     = 14
}

variable "aws_region" {
  description = "AWS region used for ECR authentication and CloudWatch logging."
  type        = string
}

variable "ami_id" {
  description = "Amazon Linux 2023 AMI ID selected by the root configuration."
  type        = string
}