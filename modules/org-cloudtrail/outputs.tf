output "trail_arn" {
  description = "Organization trail ARN."
  value       = aws_cloudtrail.org.arn
}

output "log_group_name" {
  description = "CloudWatch Logs group receiving trail events."
  value       = aws_cloudwatch_log_group.trail.name
}

output "security_alerts_topic_arn" {
  description = "SNS topic for security alarms."
  value       = aws_sns_topic.security_alerts.arn
}

output "cis_alarm_names" {
  description = "CIS benchmark alarms created."
  value       = [for a in aws_cloudwatch_metric_alarm.cis : a.alarm_name]
}
