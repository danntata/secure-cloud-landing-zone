variable "trusted_principal_arns" {
  description = "Principals (e.g. identity/security account roles or SSO) allowed to assume the baseline roles."
  type        = list(string)
}

variable "allowed_regions" {
  description = "Regions where NetworkAdmin may create resources."
  type        = list(string)
  default     = ["us-east-1"]
}

variable "max_session_seconds" {
  description = "Maximum role session duration."
  type        = number
  default     = 3600
}

variable "tags" {
  description = "Tags for all resources."
  type        = map(string)
  default     = {}
}
