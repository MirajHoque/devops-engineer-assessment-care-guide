output "instance_profile_name" {
  description = "Instance profile to attach to the EC2 instance"
  value       = aws_iam_instance_profile.ec2.name
}

output "role_arn" {
  description = "ARN of the EC2 role"
  value       = aws_iam_role.ec2.arn
}