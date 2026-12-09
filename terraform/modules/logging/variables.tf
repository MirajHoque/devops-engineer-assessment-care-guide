variable "project" {
  description = "Project name, used in the log group name"
  type        = string
}

variable "environment" {
  description = "Environment name, used in the log group name"
  type        = string
}

variable "retention_in_days" {
  description = "How long CloudWatch keeps the logs"
  type        = number
}