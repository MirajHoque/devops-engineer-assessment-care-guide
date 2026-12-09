output "state_bucket_name" {
  description = "Use this in each environment's backend config"
  value       = aws_s3_bucket.terraform_state.bucket
}