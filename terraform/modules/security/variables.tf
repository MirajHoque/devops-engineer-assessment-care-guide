variable "project" {
  description = "Project name, used in resource names"
  type        = string
}

variable "environment" {
  description = "Environment name, used in resource names"
  type        = string
}

variable "vpc_id" {
  description = "VPC where the security group is created"
  type        = string
}

variable "host_port" {
  description = "Host port published on the instance (the port opened to clients)"
  type        = number
}

variable "allowed_ingress_cidrs" {
  description = "CIDR blocks allowed to reach the app port"
  type        = list(string)
}