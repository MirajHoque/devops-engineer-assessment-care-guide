variable "aws_region" {
  type = string
}

variable "project" {
  type = string
}

variable "environment" {
  type = string

  validation {
    condition     = contains(["staging", "prod"], var.environment)
    error_message = "environment must be staging or prod."
  }
}

variable "vpc_cidr" {
  type = string
}

variable "public_subnet_cidr" {
  type = string
}

variable "availability_zone" {
  type = string
}

variable "host_port" {
  description = "Host port published on the instance; Docker maps it to container_port"
  type        = number
}

variable "allowed_ingress_cidrs" {
  type = list(string)
}

variable "log_retention_days" {
  type = number
}

variable "instance_type" {
  type = string
}

variable "image_tag" {
  type = string
}

variable "container_port" {
  type = number
}