# Organization Config aggregator + organization-wide managed rules.
# Deployed from the AUDIT account (Config delegated administrator), so auditors
# get one read-only compliance view across every account and region.

locals {
  # AWS managed rule identifiers mapped to the CIS / ISO 27001 controls they evidence.
  org_rules = {
    "cloudtrail-enabled"               = { id = "CLOUD_TRAIL_ENABLED", params = null }
    "root-account-mfa-enabled"         = { id = "ROOT_ACCOUNT_MFA_ENABLED", params = null }
    "iam-root-access-key-check"        = { id = "IAM_ROOT_ACCESS_KEY_CHECK", params = null }
    "iam-user-mfa-enabled"             = { id = "IAM_USER_MFA_ENABLED", params = null }
    "access-keys-rotated"              = { id = "ACCESS_KEYS_ROTATED", params = jsonencode({ maxAccessKeyAge = "90" }) }
    "s3-bucket-public-read-prohibited" = { id = "S3_BUCKET_PUBLIC_READ_PROHIBITED", params = null }
    "s3-bucket-ssl-requests-only"      = { id = "S3_BUCKET_SSL_REQUESTS_ONLY", params = null }
    "restricted-ssh"                   = { id = "INCOMING_SSH_DISABLED", params = null }
    "encrypted-volumes"                = { id = "ENCRYPTED_VOLUMES", params = null }
  }
}

resource "aws_iam_role" "aggregator" {
  name = "LZ-ConfigAggregator"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "config.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "aggregator" {
  role       = aws_iam_role.aggregator.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSConfigRoleForOrganizations"
}

resource "aws_config_configuration_aggregator" "org" {
  name = var.aggregator_name
  organization_aggregation_source {
    all_regions = true
    role_arn    = aws_iam_role.aggregator.arn
  }
  tags       = var.tags
  depends_on = [aws_iam_role_policy_attachment.aggregator]
}

resource "aws_config_organization_managed_rule" "this" {
  for_each          = local.org_rules
  name              = each.key
  rule_identifier   = each.value.id
  input_parameters  = each.value.params
  excluded_accounts = var.excluded_accounts
}
