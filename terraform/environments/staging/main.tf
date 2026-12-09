module "networking" {
  source = "../../modules/networking"

  project            = var.project
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  public_subnet_cidr = var.public_subnet_cidr
  availability_zone  = var.availability_zone
}

module "security" {
  source = "../../modules/security"

  project               = var.project
  environment           = var.environment
  vpc_id                = module.networking.vpc_id
  host_port             = var.host_port
  allowed_ingress_cidrs = var.allowed_ingress_cidrs
}

module "ecr" {
  source = "../../modules/ecr"

  project     = var.project
  environment = var.environment
}

module "logging" {
  source = "../../modules/logging"

  project           = var.project
  environment       = var.environment
  retention_in_days = var.log_retention_days
}

module "iam" {
  source = "../../modules/iam"

  project            = var.project
  environment        = var.environment
  ecr_repository_arn = module.ecr.repository_arn
  log_group_arn      = module.logging.log_group_arn
}

module "ec2" {
  source = "../../modules/ec2"

  project               = var.project
  environment           = var.environment
  aws_region            = var.aws_region
  instance_type         = var.instance_type
  subnet_id             = module.networking.public_subnet_id
  security_group_id     = module.security.security_group_id
  instance_profile_name = module.iam.instance_profile_name
  ecr_repository_url    = module.ecr.repository_url
  image_tag             = var.image_tag
  host_port             = var.host_port
  log_group_name        = module.logging.log_group_name
  container_port        = var.container_port
}