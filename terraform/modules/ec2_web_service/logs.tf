resource "aws_cloudwatch_log_group" "app" {
  name              = "/${var.name}/${var.environment}"
  retention_in_days = var.log_retention_days

  tags = {
    Name        = "${var.name}-${var.environment}-logs"
    Environment = var.environment
  }
}