output "alerts_topic_arn" {
  description = "SNS topic for cost and health alerts."
  value       = aws_sns_topic.alerts.arn
}

output "dashboard_name" {
  description = "CloudWatch dashboard name."
  value       = aws_cloudwatch_dashboard.workload.dashboard_name
}
