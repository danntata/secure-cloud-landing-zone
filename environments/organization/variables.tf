variable "home_region" {
  description = "Landing zone home region."
  type        = string
  default     = "us-east-1"
}

variable "management_account_id" {
  description = "Management (payer) account ID."
  type        = string
}

variable "account_emails" {
  description = "Root email per member account (use a distribution list you control)."
  type        = map(string)
}

variable "account_ids" {
  description = "Member account IDs, filled in after stage 1 (-target=module.organization). Placeholders are fine before that."
  type = object({
    security     = string
    log_archive  = string
    audit        = string
    workload_dev = string
    workload_prd = string
  })
}

variable "log_bucket_name" {
  description = "Central log archive bucket name."
  type        = string
}

variable "security_alert_emails" {
  description = "Recipients of CIS security alarms."
  type        = list(string)
  default     = []
}
