variable "project" {
  description = "Project name, used in the repository name"
  type        = string
}

variable "environment" {
  description = "Environment name, used in the repository name"
  type        = string
}

variable "max_image_count" {
  description = "Number of images to keep; older ones are expired"
  type        = number
  default     = 10
}