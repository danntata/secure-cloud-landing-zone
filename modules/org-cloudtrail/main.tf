# Organization-wide CloudTrail (deployed from the SECURITY account, registered as
# CloudTrail delegated administrator) + CloudWatch Logs + CIS AWS Foundations
# Benchmark metric-filter alarms -> encrypted SNS topic.

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region

  # CIS AWS Foundations Benchmark v3.0 section 4 style monitoring (subset).
  cis_alarms = {
    root-account-usage = {
      description = "Root user activity"
      pattern     = "{ $.userIdentity.type = \"Root\" && $.userIdentity.invokedBy NOT EXISTS && $.eventType != \"AwsServiceEvent\" }"
    }
    unauthorized-api-calls = {
      description = "AccessDenied / UnauthorizedOperation spikes"
      pattern     = "{ ($.errorCode = \"*UnauthorizedOperation\") || ($.errorCode = \"AccessDenied*\") }"
    }
    console-login-without-mfa = {
      description = "Console sign-in without MFA"
      pattern     = "{ ($.eventName = \"ConsoleLogin\") && ($.additionalEventData.MFAUsed != \"Yes\") && ($.userIdentity.type = \"IAMUser\") && ($.responseElements.ConsoleLogin = \"Success\") }"
    }
    iam-policy-changes = {
      description = "IAM policy created/changed/attached"
      pattern     = "{ ($.eventSource = iam.amazonaws.com) && (($.eventName = Put*Policy) || ($.eventName = Delete*Policy) || ($.eventName = Attach*Policy) || ($.eventName = Detach*Policy) || ($.eventName = CreatePolicy*)) }"
    }
    cloudtrail-config-changes = {
      description = "CloudTrail stopped, deleted or modified"
      pattern     = "{ ($.eventName = CreateTrail) || ($.eventName = UpdateTrail) || ($.eventName = DeleteTrail) || ($.eventName = StartLogging) || ($.eventName = StopLogging) }"
    }
    organizations-changes = {
      description = "Organizations / SCP changes"
      pattern     = "{ ($.eventSource = organizations.amazonaws.com) && (($.eventName = AttachPolicy) || ($.eventName = DetachPolicy) || ($.eventName = UpdatePolicy) || ($.eventName = CreatePolicy) || ($.eventName = DeletePolicy) || ($.eventName = MoveAccount)) }"
    }
    security-group-changes = {
      description = "Security group rules changed"
      pattern     = "{ ($.eventName = AuthorizeSecurityGroupIngress) || ($.eventName = AuthorizeSecurityGroupEgress) || ($.eventName = RevokeSecurityGroupIngress) || ($.eventName = CreateSecurityGroup) || ($.eventName = DeleteSecurityGroup) }"
    }
  }
}

# ------------------------------------------------------------------ KMS for CWL + SNS
resource "aws_kms_key" "security" {
  description         = "CMK for security alerting (CloudWatch Logs + SNS)"
  enable_key_rotation = true
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "KeyAdministration"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${local.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "CloudWatchLogs"
        Effect    = "Allow"
        Principal = { Service = "logs.${local.region}.amazonaws.com" }
        Action    = ["kms:Encrypt*", "kms:Decrypt*", "kms:ReEncrypt*", "kms:GenerateDataKey*", "kms:Describe*"]
        Resource  = "*"
        Condition = {
          ArnLike = { "kms:EncryptionContext:aws:logs:arn" = "arn:aws:logs:${local.region}:${local.account_id}:log-group:*" }
        }
      },
      {
        Sid       = "CloudWatchAlarmsToSns"
        Effect    = "Allow"
        Principal = { Service = "cloudwatch.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey*"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:SourceAccount" = local.account_id } }
      },
    ]
  })
  tags = var.tags
}

# ------------------------------------------------------------------ CloudWatch Logs
resource "aws_cloudwatch_log_group" "trail" {
  name              = "/aws/cloudtrail/${var.trail_name}"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.security.arn
  tags              = var.tags
}

resource "aws_iam_role" "trail_to_cwl" {
  name = "LZ-CloudTrailToCloudWatchLogs"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "cloudtrail.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "aws:SourceAccount" = local.account_id } }
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy" "trail_to_cwl" {
  name = "write-trail-log-group"
  role = aws_iam_role.trail_to_cwl.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.trail.arn}:*"
    }]
  })
}

# ------------------------------------------------------------------ the trail
resource "aws_cloudtrail" "org" {
  #checkov:skip=CKV_AWS_252:Per-log-file SNS notifications are noise; alerting is done with CIS metric filters below
  name                          = var.trail_name
  is_organization_trail         = true
  is_multi_region_trail         = true
  include_global_service_events = true # IAM, STS, CloudFront... are logged in us-east-1
  enable_log_file_validation    = true # SHA-256 digest files prove logs weren't altered
  s3_bucket_name                = var.s3_bucket_name
  kms_key_id                    = var.s3_kms_key_arn
  cloud_watch_logs_group_arn    = "${aws_cloudwatch_log_group.trail.arn}:*"
  cloud_watch_logs_role_arn     = aws_iam_role.trail_to_cwl.arn

  event_selector {
    read_write_type           = "All"
    include_management_events = true
  }

  tags       = var.tags
  depends_on = [aws_iam_role_policy.trail_to_cwl]
}

# ------------------------------------------------------------------ alerting
resource "aws_sns_topic" "security_alerts" {
  name              = "lz-security-alerts"
  kms_master_key_id = aws_kms_key.security.arn
  tags              = var.tags
}

resource "aws_sns_topic_subscription" "email" {
  for_each  = toset(var.alert_emails)
  topic_arn = aws_sns_topic.security_alerts.arn
  protocol  = "email"
  endpoint  = each.value
}

resource "aws_cloudwatch_log_metric_filter" "cis" {
  for_each       = local.cis_alarms
  name           = "cis-${each.key}"
  log_group_name = aws_cloudwatch_log_group.trail.name
  pattern        = each.value.pattern

  metric_transformation {
    name      = each.key
    namespace = "LZ/CISBenchmark"
    value     = "1"
  }
}

resource "aws_cloudwatch_metric_alarm" "cis" {
  for_each            = local.cis_alarms
  alarm_name          = "cis-${each.key}"
  alarm_description   = each.value.description
  namespace           = "LZ/CISBenchmark"
  metric_name         = each.key
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.security_alerts.arn]
  tags                = var.tags
  depends_on          = [aws_cloudwatch_log_metric_filter.cis]
}
