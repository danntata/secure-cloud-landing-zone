variable "s3_bucket_name" {
  description = "Central log-archive bucket for Config snapshots/history."
  type        = string
}

variable "s3_kms_key_arn" {
  description = "Log-archive CMK."
  type        = string
}

variable "record_global_resources" {
  description = "Record IAM (global) resources; enable in ONE home region only to avoid duplicates."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Tags for all resources."
  type        = map(string)
  default     = {}
}
