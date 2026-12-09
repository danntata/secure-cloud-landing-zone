output "bucket_name" {
  description = "Central log bucket name."
  value       = aws_s3_bucket.logs.bucket
}

output "bucket_arn" {
  description = "Central log bucket ARN."
  value       = aws_s3_bucket.logs.arn
}

output "kms_key_arn" {
  description = "CMK ARN used for log encryption."
  value       = aws_kms_key.logs.arn
}
