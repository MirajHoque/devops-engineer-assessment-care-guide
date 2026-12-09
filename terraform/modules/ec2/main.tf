# Latest Amazon Linux 2023 AMI
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}

resource "aws_instance" "app" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = var.instance_type
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [var.security_group_id]
  iam_instance_profile        = var.instance_profile_name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    region         = var.aws_region
    ecr_registry   = local.ecr_registry
    image_uri      = local.image_uri
    log_group_name = var.log_group_name
    host_port      = var.host_port
    container_port = var.container_port
    container_name = local.name
  })
  user_data_replace_on_change = true

  # IMDSv2 only (blocks the classic SSRF credential-theft path)
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_size = var.root_volume_size
    volume_type = "gp3"
    encrypted   = true
  }

  # A newer AMI should not silently replace a running instance
  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = "${local.name}-app"
  }
}