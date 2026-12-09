resource "aws_security_group" "app" {
  name        = "${local.name}-app-sg"
  description = "Allow the app port in; HTTPS out"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${local.name}-app-sg"
  }
}

# Inbound: only the application port, only from allowed CIDRs. No SSH.
resource "aws_vpc_security_group_ingress_rule" "app" {
  for_each = toset(var.allowed_ingress_cidrs)

  security_group_id = aws_security_group.app.id
  description       = "App port from ${each.value}"
  ip_protocol       = "tcp"
  from_port         = var.host_port
  to_port           = var.host_port
  cidr_ipv4         = each.value
}

# Outbound: HTTPS only (ECR, CloudWatch Logs, SSM, package repos)
resource "aws_vpc_security_group_egress_rule" "https" {
  security_group_id = aws_security_group.app.id
  description       = "HTTPS to the internet"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}