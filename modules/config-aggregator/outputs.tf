output "aggregator_arn" {
  description = "Organization Config aggregator ARN."
  value       = aws_config_configuration_aggregator.org.arn
}

output "org_rule_names" {
  description = "Organization-wide Config rules."
  value       = keys(aws_config_organization_managed_rule.this)
}
