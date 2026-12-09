mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "555555555555" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1", name = "us-east-1" }
  }
  mock_resource "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:us-east-1:555555555555:lz-dev-alerts" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:555555555555:key/mock" }
  }
}
variables {
  environment        = "dev"
  monthly_budget_usd = 500
}
run "budget_alerts_at_80_percent_to_sns" {
  command = apply
  assert {
    condition = anytrue([for n in aws_budgets_budget.monthly.notification :
    n.threshold == 80 && n.notification_type == "ACTUAL" && contains(n.subscriber_sns_topic_arns, aws_sns_topic.alerts.arn)])
    error_message = "Budget must alert to SNS at 80% of actual spend."
  }
  assert {
    condition     = anytrue([for n in aws_budgets_budget.monthly.notification : n.notification_type == "FORECASTED"])
    error_message = "Budget must also alert on forecast overrun."
  }
}
run "dashboard_has_cpu_network_and_error_widgets" {
  command = apply
  assert {
    condition     = length(jsondecode(aws_cloudwatch_dashboard.workload.dashboard_body).widgets) == 4
    error_message = "Expected 4 dashboard widgets."
  }
  assert {
    condition = alltrue([for t in ["CPU", "Network", "5xx", "Lambda errors"] :
    strcontains(aws_cloudwatch_dashboard.workload.dashboard_body, t)])
    error_message = "Dashboard must show CPU, network and error rates."
  }
}
run "alert_topic_is_cmk_encrypted" {
  command = apply
  assert {
    condition     = aws_sns_topic.alerts.kms_master_key_id == aws_kms_key.alerts.arn
    error_message = "Alert topic must use the CMK (Budgets cannot use the AWS-managed key)."
  }
}
