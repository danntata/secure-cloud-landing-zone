# Workload account baseline: least-privilege IAM, Config recording, monitoring and budget.

variable "home_region" {
  description = "Home region."
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Environment name."
  type        = string
}

variable "workload_account_id" {
  description = "Target workload account ID."
  type        = string
}

variable "security_account_id" {
  description = "Security account whose roles may assume the baseline roles."
  type        = string
}

variable "log_bucket_name" {
  description = "Central log archive bucket."
  type        = string
}

variable "log_kms_key_arn" {
  description = "Log archive CMK ARN."
  type        = string
}

variable "monthly_budget_usd" {
  description = "Projected monthly spend."
  type        = number
}

variable "alert_emails" {
  description = "Cost/health alert recipients."
  type        = list(string)
  default     = []
}

locals {
  tags = { ManagedBy = "terraform", Stack = "landing-zone", Environment = var.environment }
}

provider "aws" {
  region = var.home_region
  assume_role { role_arn = "arn:aws:iam::${var.workload_account_id}:role/OrganizationAccountAccessRole" }
  default_tags { tags = local.tags }
}

module "iam_baseline" {
  source                 = "../../modules/iam-baseline"
  trusted_principal_arns = ["arn:aws:iam::${var.security_account_id}:root"]
  allowed_regions        = [var.home_region]
  tags                   = local.tags
}

module "config_recorder" {
  source                  = "../../modules/config-recorder"
  s3_bucket_name          = var.log_bucket_name
  s3_kms_key_arn          = var.log_kms_key_arn
  record_global_resources = true
  tags                    = local.tags
}

module "monitoring" {
  source             = "../../modules/monitoring"
  environment        = var.environment
  monthly_budget_usd = var.monthly_budget_usd
  alert_emails       = var.alert_emails
  tags               = local.tags
}

output "dashboard" {
  description = "CloudWatch dashboard name."
  value       = module.monitoring.dashboard_name
}

output "roles" {
  description = "Baseline role ARNs."
  value       = { auditor = module.iam_baseline.auditor_role_arn, network_admin = module.iam_baseline.network_admin_role_arn }
}
