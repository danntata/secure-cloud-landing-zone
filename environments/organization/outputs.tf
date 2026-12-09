output "organization_id" {
  description = "AWS Organization ID."
  value       = module.organization.organization_id
}

output "account_ids" {
  description = "Created member accounts (copy into terraform.tfvars after stage 1)."
  value       = module.organization.account_ids
}

output "scp_attachments" {
  description = "Guardrails and where they are attached."
  value       = module.organization.scp_attachments
}

output "log_bucket" {
  description = "Central log archive bucket."
  value       = module.log_archive.bucket_name
}

output "org_trail_arn" {
  description = "Organization CloudTrail ARN."
  value       = module.org_cloudtrail.trail_arn
}

output "cis_alarms" {
  description = "CIS benchmark alarms."
  value       = module.org_cloudtrail.cis_alarm_names
}

output "config_rules" {
  description = "Organization-wide AWS Config rules."
  value       = module.config_aggregator.org_rule_names
}
