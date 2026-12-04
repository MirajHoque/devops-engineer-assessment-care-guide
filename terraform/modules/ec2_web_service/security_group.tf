resource "aws_security_group" "app" {
  name        = "${var.name}-${var.environment}-app"
  description = "Allow HTTP access to the web service from approved IPv4 ranges."
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTP from approved CIDRs"
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = var.allowed_http_cidrs
  }

  egress {
    description = "Outbound access for SSM, ECR, logs, and system updates"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.name}-${var.environment}-app"
    Environment = var.environment
  }
}