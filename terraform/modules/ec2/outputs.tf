output "instance_id" {
  description = "ID of the EC2 instance (use with SSM Session Manager)"
  value       = aws_instance.app.id
}

output "public_ip" {
  description = "Public IP address of the instance"
  value       = aws_instance.app.public_ip
}