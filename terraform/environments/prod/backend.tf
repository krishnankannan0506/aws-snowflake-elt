terraform {
  backend "s3" {
    bucket       = "krish-tfstate-265842964406"
    key          = "snowflake-elt/prod/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
    encrypt      = true
  }
}
