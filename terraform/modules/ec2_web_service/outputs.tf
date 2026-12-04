output "instance_id" {
  description = "ID of the EC2 instance running the web service."
  value       = aws_instance.app.id
}

output "public_ip" {
  description = "Public IPv4 address of the web service instance."
  value       = aws_instance.app.public_ip
}