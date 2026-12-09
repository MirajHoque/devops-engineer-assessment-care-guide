locals {
  name = "${var.project}-${var.environment}"

  # "123456789012.dkr.ecr.region.amazonaws.com/repo" -> registry part only
  ecr_registry = split("/", var.ecr_repository_url)[0]
  image_uri    = "${var.ecr_repository_url}:${var.image_tag}"
}