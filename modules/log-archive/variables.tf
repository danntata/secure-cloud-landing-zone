variable "bucket_name" {
  description = "Globally unique name of the central log bucket."
  type        = string
}

variable "organization_id" {
  description = "AWS Organization ID; only this org's services may write logs."
  type        = string
}

variable "trail_owner_account_ids" {
  description = "Accounts allowed to own the organization trail (management and/or CloudTrail delegated admin)."
  type        = list(string)
}

variable "trail_name" {
  description = "Name of the organization CloudTrail trail."
  type        = string
}

variable "reader_account_ids" {
  description = "Accounts (e.g. audit/security) allowed to decrypt and read logs."
  type        = list(string)
  default     = []
}

variable "retention_days" {
  description = "Days before log objects expire."
  type        = number
  default     = 365
  validation {
    condition     = var.retention_days >= 90
    error_message = "Keep audit logs for at least 90 days."
  }
}

variable "glacier_transition_days" {
  description = "Days before logs move to Glacier Flexible Retrieval."
  type        = number
  default     = 90
}

variable "object_lock_days" {
  description = "WORM retention (GOVERNANCE mode) in days; 0 disables Object Lock."
  type        = number
  default     = 0
}

variable "tags" {
  description = "Tags for all resources."
  type        = map(string)
  default     = {}
}
