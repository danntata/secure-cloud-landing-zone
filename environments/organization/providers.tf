# One provider per account. Member-account providers assume the role that
# AWS Organizations creates in every new account.

provider "aws" {
  alias  = "management"
  region = var.home_region
  default_tags { tags = local.tags }
}

provider "aws" {
  alias  = "security"
  region = var.home_region
  assume_role { role_arn = "arn:aws:iam::${var.account_ids.security}:role/OrganizationAccountAccessRole" }
  default_tags { tags = local.tags }
}

provider "aws" {
  alias  = "log_archive"
  region = var.home_region
  assume_role { role_arn = "arn:aws:iam::${var.account_ids.log_archive}:role/OrganizationAccountAccessRole" }
  default_tags { tags = local.tags }
}

provider "aws" {
  alias  = "audit"
  region = var.home_region
  assume_role { role_arn = "arn:aws:iam::${var.account_ids.audit}:role/OrganizationAccountAccessRole" }
  default_tags { tags = local.tags }
}
