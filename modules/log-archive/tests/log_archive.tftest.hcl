mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "333333333333" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::mock-bucket" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:333333333333:key/mock" }
  }
}

variables {
  bucket_name             = "lz-org-logs-test"
  organization_id         = "o-mock123456"
  trail_owner_account_ids = ["111111111111", "222222222222"]
  trail_name              = "org-trail"
  reader_account_ids      = ["444444444444"]
  object_lock_days        = 365
}

run "bucket_is_versioned_kms_encrypted_and_private" {
  command = apply
  assert {
    condition     = aws_s3_bucket_versioning.logs.versioning_configuration[0].status == "Enabled"
    error_message = "Log bucket must be versioned."
  }
  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.logs.rule).apply_server_side_encryption_by_default).sse_algorithm == "aws:kms"
    error_message = "Log bucket must use SSE-KMS."
  }
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.logs.block_public_acls,
      aws_s3_bucket_public_access_block.logs.block_public_policy,
      aws_s3_bucket_public_access_block.logs.ignore_public_acls,
      aws_s3_bucket_public_access_block.logs.restrict_public_buckets,
    ])
    error_message = "All four public-access blocks must be on."
  }
  assert {
    condition     = aws_kms_key.logs.enable_key_rotation
    error_message = "CMK rotation must be enabled."
  }
}

run "object_lock_enabled_when_requested" {
  command = plan
  assert {
    condition     = aws_s3_bucket.logs.object_lock_enabled && length(aws_s3_bucket_object_lock_configuration.logs) == 1
    error_message = "Object Lock must be enabled when object_lock_days > 0."
  }
}

run "bucket_policy_enforces_tls_and_scopes_cloudtrail" {
  command = apply
  assert {
    condition = anytrue([
      for s in jsondecode(aws_s3_bucket_policy.logs.policy).Statement :
      s.Effect == "Deny" && try(s.Condition.Bool["aws:SecureTransport"], "") == "false"
    ])
    error_message = "Bucket policy must deny non-TLS access."
  }
  assert {
    condition = alltrue([
      for s in jsondecode(aws_s3_bucket_policy.logs.policy).Statement :
      can(s.Condition) if s.Effect == "Allow"
    ])
    error_message = "Every Allow statement must be scoped with a Condition (confused-deputy protection)."
  }
}

run "short_retention_rejected" {
  command = plan
  variables { retention_days = 30 }
  expect_failures = [var.retention_days]
}
