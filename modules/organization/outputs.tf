output "organization_id" {
  description = "AWS Organization ID (o-xxxxxxxxxx)."
  value       = aws_organizations_organization.this.id
}

output "root_id" {
  description = "Organization root ID."
  value       = local.root_id
}

output "ou_ids" {
  description = "OU key => OU ID."
  value       = local.ou_ids
}

output "account_ids" {
  description = "Account key => AWS account ID."
  value       = { for k, a in aws_organizations_account.this : k => a.id }
}

output "scp_attachments" {
  description = "Every SCP attachment as \"policy:target\"."
  value       = keys(local.attachments)
}
