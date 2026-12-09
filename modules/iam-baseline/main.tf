# Account IAM baseline: password policy, Access Analyzer, and least-privilege roles.
# Every role requires MFA to assume and has a 1-hour session cap.

locals {
  assume_with_mfa = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = var.trusted_principal_arns }
      Action    = "sts:AssumeRole"
      Condition = {
        Bool            = { "aws:MultiFactorAuthPresent" = "true" }
        NumericLessThan = { "aws:MultiFactorAuthAge" = "3600" }
      }
    }]
  })
}

resource "aws_iam_account_password_policy" "this" {
  minimum_password_length        = 14
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  password_reuse_prevention      = 24
  max_password_age               = 90
}

resource "aws_accessanalyzer_analyzer" "account" {
  analyzer_name = "lz-account-analyzer"
  type          = "ACCOUNT"
  tags          = var.tags
}

# ------------------------------------------------------------------ Auditor (read metadata, not data)
resource "aws_iam_role" "auditor" {
  name                 = "LZ-Auditor"
  description          = "Read-only security audit: configuration metadata, no access to data contents."
  assume_role_policy   = local.assume_with_mfa
  max_session_duration = var.max_session_seconds
  tags                 = var.tags
}

resource "aws_iam_role_policy_attachment" "auditor" {
  # SecurityAudit + ViewOnlyAccess instead of ReadOnlyAccess: ReadOnlyAccess
  # includes s3:GetObject, dynamodb:GetItem etc., i.e. it can read customer data.
  for_each   = toset(["arn:aws:iam::aws:policy/SecurityAudit", "arn:aws:iam::aws:policy/job-function/ViewOnlyAccess"])
  role       = aws_iam_role.auditor.name
  policy_arn = each.value
}

# ------------------------------------------------------------------ NetworkAdmin (create VPC + SG only)
resource "aws_iam_policy" "network_admin" {
  name        = "LZ-NetworkAdmin"
  description = "Create VPCs and security groups in approved regions only."
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "CreateNetworkPrimitives"
        Effect   = "Allow"
        Action   = ["ec2:CreateVpc", "ec2:CreateSecurityGroup"]
        Resource = "*"
        Condition = {
          StringEquals = { "aws:RequestedRegion" = var.allowed_regions }
        }
      },
      {
        Sid      = "TagOnlyAtCreation"
        Effect   = "Allow"
        Action   = "ec2:CreateTags"
        Resource = "*"
        Condition = {
          StringEquals = { "ec2:CreateAction" = ["CreateVpc", "CreateSecurityGroup"] }
        }
      },
      {
        Sid      = "ReadNetworkState"
        Effect   = "Allow"
        Action   = ["ec2:DescribeVpcs", "ec2:DescribeSecurityGroups", "ec2:DescribeSubnets"]
        Resource = "*"
      },
    ]
  })
  tags = var.tags
}

resource "aws_iam_role" "network_admin" {
  name                 = "LZ-NetworkAdmin"
  assume_role_policy   = local.assume_with_mfa
  max_session_duration = var.max_session_seconds
  tags                 = var.tags
}

resource "aws_iam_role_policy_attachment" "network_admin" {
  role       = aws_iam_role.network_admin.name
  policy_arn = aws_iam_policy.network_admin.arn
}
