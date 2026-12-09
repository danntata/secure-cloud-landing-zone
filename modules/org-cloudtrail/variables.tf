variable "trail_name" {
  description = "Organization trail name."
  type        = string
  default     = "org-trail"
}

variable "s3_bucket_name" {
  description = "Central log-archive bucket (in the log archive account)."
  type        = string
}

variable "s3_kms_key_arn" {
  description = "CMK in the log archive account used to encrypt trail files."
  type        = string
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention for the trail log group."
  type        = number
  default     = 365
}

variable "alert_emails" {
  description = "Optional email subscribers for security alarms."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags for all resources."
  type        = map(string)
  default     = {}
}
