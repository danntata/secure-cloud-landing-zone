variable "aggregator_name" {
  description = "Name of the organization-wide Config aggregator."
  type        = string
  default     = "org-aggregator"
}

variable "excluded_accounts" {
  description = "Accounts excluded from organization Config rules (e.g. management)."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags for all resources."
  type        = map(string)
  default     = {}
}
