variable "project" {
  description = "Project name, used in resource names"
  type        = string
}

variable "environment" {
  description = "Environment name, used in resource names"
  type        = string
}

variable "aws_region" {
  description = "AWS region (used by the ECR login and the log driver)"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type (pick a Free Tier eligible one)"
  type        = string
}

variable "subnet_id" {
  description = "Subnet to launch the instance in"
  type        = string
}

variable "security_group_id" {
  description = "Security group to attach"
  type        = string
}

variable "instance_profile_name" {
  description = "IAM instance profile to attach"
  type        = string
}

variable "ecr_repository_url" {
  description = "ECR repository URL that holds the app image"
  type        = string
}

variable "image_tag" {
  description = "Image tag to run"
  type        = string
}

variable "host_port" {
  description = "Host port published on the instance (opened in the security group)"
  type        = number
}

variable "log_group_name" {
  description = "CloudWatch log group for container logs"
  type        = string
}

variable "root_volume_size" {
  description = "Root volume size in GiB"
  type        = number
  default     = 8
}

variable "container_port" {
  description = "Port the application listens on inside the container"
  type        = number
}