variable "environment" {
  description = "Environment name (dev, prod)."
  type        = string
}

variable "monthly_budget_usd" {
  description = "Projected monthly cost; alerts fire at 80% actual and 100% forecast."
  type        = number
}

variable "alert_threshold_percent" {
  description = "Actual-spend alert threshold as % of budget."
  type        = number
  default     = 80
}

variable "alert_emails" {
  description = "Email subscribers for cost and health alerts."
  type        = list(string)
  default     = []
}

variable "cpu_alarm_threshold" {
  description = "Average EC2 CPU % that raises an alarm."
  type        = number
  default     = 80
}

variable "tags" {
  description = "Tags for all resources."
  type        = map(string)
  default     = {}
}
