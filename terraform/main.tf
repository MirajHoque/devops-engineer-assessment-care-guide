module "ec2_web_service" {
  source = "./modules/ec2_web_service"

  name               = var.service_name
  environment        = var.environment
  instance_type      = var.instance_type
  vpc_id             = aws_vpc.app.id
  subnet_id          = aws_subnet.public.id
  ecr_repository_arn = aws_ecr_repository.app.arn
  image_uri          = var.image_uri
  allowed_http_cidrs = var.allowed_http_cidrs
  app_port           = var.app_port
  log_retention_days = var.log_retention_days
  aws_region         = var.aws_region
  ami_id             = data.aws_ssm_parameter.al2023_ami.value
  count              = var.deploy_instance ? 1 : 0
}