variable "organizational_units" {
  description = "OU key => { name, parent } where parent is \"root\" or another OU key (max one level of nesting)."
  type = map(object({
    name   = string
    parent = string
  }))
}

variable "accounts" {
  description = "Member accounts to create: key => { name, email, ou }."
  type = map(object({
    name  = string
    email = string
    ou    = string
  }))
}

variable "scps" {
  description = "SCPs: key => { file = path to JSON policy, description, targets = list of OU keys or \"root\" }."
  type = map(object({
    file        = string
    description = string
    targets     = list(string)
  }))
}

variable "delegated_administrators" {
  description = "Service principal => account key that administers it for the whole organization."
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Tags applied to every taggable resource."
  type        = map(string)
  default     = {}
}
