# Landing zone core. Two-stage deploy (account IDs must exist before member providers can assume roles):
#   1) terraform apply -target=module.organization
#   2) put the new account IDs in terraform.tfvars, then terraform apply

locals {
  tags    = { ManagedBy = "terraform", Stack = "landing-zone", DataClass = "internal" }
  scp_dir = "${path.module}/../../policies/scp"
  trail   = "org-trail"
}

module "organization" {
  source    = "../../modules/organization"
  providers = { aws = aws.management }

  organizational_units = {
    security  = { name = "Security", parent = "root" }
    workloads = { name = "Workloads", parent = "root" }
    prod      = { name = "Prod", parent = "workloads" }
    nonprod   = { name = "NonProd", parent = "workloads" }
    suspended = { name = "Suspended", parent = "root" }
  }

  accounts = {
    security     = { name = "security", email = var.account_emails.security, ou = "security" }
    log_archive  = { name = "log-archive", email = var.account_emails.log_archive, ou = "security" }
    audit        = { name = "audit", email = var.account_emails.audit, ou = "security" }
    workload_dev = { name = "workload-dev", email = var.account_emails.workload_dev, ou = "nonprod" }
    workload_prd = { name = "workload-prod", email = var.account_emails.workload_prd, ou = "prod" }
  }

  scps = {
    protect-security-baseline = {
      file        = "${local.scp_dir}/protect-security-baseline.json"
      description = "CloudTrail/Config/Access Analyzer cannot be disabled; accounts cannot leave the org"
      targets     = ["root"]
    }
    deny-root-user = {
      file        = "${local.scp_dir}/deny-root-user.json"
      description = "Member-account root users cannot act"
      targets     = ["root"]
    }
    deny-iam-access-keys = {
      file        = "${local.scp_dir}/deny-iam-access-keys.json"
      description = "No long-lived IAM access keys except for platform admins"
      targets     = ["workloads", "security"]
    }
    deny-ec2-unapproved-regions = {
      file        = "${local.scp_dir}/deny-ec2-unapproved-regions.json"
      description = "EC2 instances only in us-east-1"
      targets     = ["workloads"]
    }
  }

  delegated_administrators = {
    "cloudtrail.amazonaws.com" = "security"
    "config.amazonaws.com"     = "audit"
  }
  tags = local.tags
}

module "log_archive" {
  source    = "../../modules/log-archive"
  providers = { aws = aws.log_archive }

  bucket_name             = var.log_bucket_name
  organization_id         = module.organization.organization_id
  trail_name              = local.trail
  trail_owner_account_ids = [var.management_account_id, var.account_ids.security]
  reader_account_ids      = [var.account_ids.audit, var.account_ids.security]
  retention_days          = 2555 # ~7 years, typical financial-services record retention
  glacier_transition_days = 90
  object_lock_days        = 365
  tags                    = local.tags
}

module "org_cloudtrail" {
  source    = "../../modules/org-cloudtrail"
  providers = { aws = aws.security }

  trail_name         = local.trail
  s3_bucket_name     = module.log_archive.bucket_name
  s3_kms_key_arn     = module.log_archive.kms_key_arn
  log_retention_days = 365
  alert_emails       = var.security_alert_emails
  tags               = local.tags

  depends_on = [module.organization, module.log_archive]
}

module "config_aggregator" {
  source    = "../../modules/config-aggregator"
  providers = { aws = aws.audit }

  excluded_accounts = [var.management_account_id]
  tags              = local.tags
  depends_on        = [module.organization]
}

module "config_recorder_security" {
  source                  = "../../modules/config-recorder"
  providers               = { aws = aws.security }
  s3_bucket_name          = module.log_archive.bucket_name
  s3_kms_key_arn          = module.log_archive.kms_key_arn
  record_global_resources = true
  tags                    = local.tags
}

module "config_recorder_log_archive" {
  source                  = "../../modules/config-recorder"
  providers               = { aws = aws.log_archive }
  s3_bucket_name          = module.log_archive.bucket_name
  s3_kms_key_arn          = module.log_archive.kms_key_arn
  record_global_resources = true
  tags                    = local.tags
}

module "config_recorder_audit" {
  source                  = "../../modules/config-recorder"
  providers               = { aws = aws.audit }
  s3_bucket_name          = module.log_archive.bucket_name
  s3_kms_key_arn          = module.log_archive.kms_key_arn
  record_global_resources = true
  tags                    = local.tags
}

module "iam_baseline_audit" {
  source                 = "../../modules/iam-baseline"
  providers              = { aws = aws.audit }
  trusted_principal_arns = ["arn:aws:iam::${var.account_ids.security}:root"]
  tags                   = local.tags
}
