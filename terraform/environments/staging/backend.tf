terraform {
  backend "s3" {
    bucket       = "care-guide-tfstate-miraj-32444"
    key          = "staging/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true
  }
}