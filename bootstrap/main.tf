# One-time bootstrap of the Terraform remote-state backend in the MANAGEMENT account.
# Applied with local state, then every other root uses this bucket.

variable "state_bucket_name" {
  description = "Globally unique name for the Terraform state bucket."
  type        = string
}

variable "region" {
  description = "Home region."
  type        = string
  default     = "us-east-1"
}

variable "create_dynamodb_lock_table" {
  description = "Create a DynamoDB lock table for Terraform < 1.10 / existing pipelines. Terraform >= 1.10 can lock natively in S3 (use_lockfile)."
  type        = bool
  default     = true
}

provider "aws" {
  region = var.region
  default_tags {
    tags = { ManagedBy = "terraform", Stack = "lz-bootstrap" }
  }
}

data "aws_caller_identity" "current" {}

resource "aws_kms_key" "state" {
  description         = "CMK for Terraform state"
  enable_key_rotation = true
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "AccountAdministration"
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
      Action    = "kms:*"
      Resource  = "*"
    }]
  })
}

resource "aws_s3_bucket" "state" {
  #checkov:skip=CKV_AWS_18:Accepted - state access is audited via CloudTrail; a dedicated access-log bucket for one bucket is out of scope for the lab
  #checkov:skip=CKV_AWS_144:Accepted - versioning + prevent_destroy; cross-region replication is a production DR enhancement
  #checkov:skip=CKV2_AWS_62:Accepted - no consumer for state-object event notifications
  bucket = var.state_bucket_name
  lifecycle { prevent_destroy = true }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" } # recover from a corrupted/overwritten state
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.state.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "expire-old-state-versions"
    status = "Enabled"
    filter {}
    noncurrent_version_expiration {
      noncurrent_days           = 90
      newer_noncurrent_versions = 10 # always keep the last 10 state versions
    }
    abort_incomplete_multipart_upload { days_after_initiation = 7 }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyInsecureTransport"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource  = [aws_s3_bucket.state.arn, "${aws_s3_bucket.state.arn}/*"]
      Condition = { Bool = { "aws:SecureTransport" = "false" } }
    }]
  })
}

resource "aws_dynamodb_table" "lock" {
  count        = var.create_dynamodb_lock_table ? 1 : 0
  name         = "terraform-state-lock"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
  point_in_time_recovery { enabled = true }
  server_side_encryption {
    enabled     = true
    kms_key_arn = aws_kms_key.state.arn
  }
}

output "backend_config" {
  description = "Paste into environments/*/backend.hcl."
  value = {
    bucket         = aws_s3_bucket.state.id
    region         = var.region
    encrypt        = true
    kms_key_id     = aws_kms_key.state.arn
    use_lockfile   = true
    dynamodb_table = try(aws_dynamodb_table.lock[0].name, null)
  }
}
