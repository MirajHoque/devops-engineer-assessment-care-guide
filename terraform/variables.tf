variable "aws_region" {
  description = "AWS region where the application infrastructure will be deployed"
  type        = string
}

variable "service_name" {
  description = "Name used to identify this service's resources"
  type        = string
  default     = "devops-assessment-service"
}

variable "environment" {
  description = "Deployment environment."
  type        = string

  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "Environment must be staging or production"
  }
}

variable "vpc_cidr" {
  description = "CIDR block for the environment's VPC"
  type        = string
}

variable "public_subnet_cidr" {
  description = "CIDR block for the public subnet"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for the web service"
  type        = string
  default     = "t3.micro"
}

variable "image_uri" {
  description = "Immutable ECR image URI to deploy"
  type        = string
}

variable "allowed_http_cidrs" {
  description = "Public IPv4 CIDR ranges allowed to reach the application"
  type        = list(string)
}

variable "app_port" {
  description = "Port the application listens on inside the container"
  type        = number
  default     = 8000
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention period"
  type        = number
  default     = 14
}

variable "deploy_instance" {
  description = "Whether to create the EC2 application instance"
  type        = bool
  default     = false
}