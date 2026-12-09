output "auditor_role_arn" {
  description = "Auditor role ARN."
  value       = aws_iam_role.auditor.arn
}

output "network_admin_role_arn" {
  description = "NetworkAdmin role ARN."
  value       = aws_iam_role.network_admin.arn
}
