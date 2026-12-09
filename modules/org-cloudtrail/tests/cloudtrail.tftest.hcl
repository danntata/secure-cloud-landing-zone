mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "222222222222" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1", name = "us-east-1" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:222222222222:log-group:/aws/cloudtrail/org-trail" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::222222222222:role/LZ-CloudTrailToCloudWatchLogs" }
  }
  mock_resource "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:us-east-1:222222222222:lz-security-alerts" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:222222222222:key/mock" }
  }
}

variables {
  s3_bucket_name = "lz-org-logs-test"
  s3_kms_key_arn = "arn:aws:kms:us-east-1:333333333333:key/mock"
}

run "trail_is_org_wide_multi_region_and_validated" {
  command = apply
  assert {
    condition     = aws_cloudtrail.org.is_organization_trail && aws_cloudtrail.org.is_multi_region_trail
    error_message = "Trail must be an organization, multi-region trail."
  }
  assert {
    condition     = aws_cloudtrail.org.include_global_service_events
    error_message = "Global service events (IAM/STS) must be included."
  }
  assert {
    condition     = aws_cloudtrail.org.enable_log_file_validation
    error_message = "Log file integrity validation must be on."
  }
  assert {
    condition     = aws_cloudtrail.org.kms_key_id == var.s3_kms_key_arn
    error_message = "Trail files must be encrypted with the log-archive CMK."
  }
}

run "trail_streams_to_encrypted_cloudwatch_logs" {
  command = apply
  assert {
    condition     = startswith(aws_cloudtrail.org.cloud_watch_logs_group_arn, aws_cloudwatch_log_group.trail.arn)
    error_message = "Trail must deliver to the CloudWatch log group."
  }
  assert {
    condition     = aws_cloudwatch_log_group.trail.kms_key_id != null
    error_message = "Log group must be KMS encrypted."
  }
}

run "cis_alarms_cover_root_mfa_and_iam" {
  command = apply
  assert {
    condition     = length(aws_cloudwatch_metric_alarm.cis) == 7
    error_message = "Expected 7 CIS alarms."
  }
  assert {
    condition     = alltrue([for k in ["root-account-usage", "console-login-without-mfa", "iam-policy-changes"] : contains(keys(aws_cloudwatch_metric_alarm.cis), k)])
    error_message = "Core CIS alarms missing."
  }
  assert {
    condition     = alltrue([for a in aws_cloudwatch_metric_alarm.cis : contains(a.alarm_actions, aws_sns_topic.security_alerts.arn)])
    error_message = "Every alarm must notify the security topic."
  }
}
