# AWS Organization, OU hierarchy, member accounts, SCP guardrails and
# delegated administrators. Deployed with the MANAGEMENT account provider.
#
# Note: SCPs never restrict the management account itself, which is why no
# workloads run there and it is reserved for billing and org administration.

resource "aws_organizations_organization" "this" {
  feature_set = "ALL"

  aws_service_access_principals = [
    "cloudtrail.amazonaws.com",
    "config.amazonaws.com",
    "config-multiaccountsetup.amazonaws.com",
    "access-analyzer.amazonaws.com",
    "sso.amazonaws.com",
  ]

  enabled_policy_types = ["SERVICE_CONTROL_POLICY"]
}

locals {
  root_id = aws_organizations_organization.this.roots[0].id

  top_level_ous = { for k, v in var.organizational_units : k => v if v.parent == "root" }
  child_ous     = { for k, v in var.organizational_units : k => v if v.parent != "root" }

  ou_ids = merge(
    { for k, ou in aws_organizations_organizational_unit.top : k => ou.id },
    { for k, ou in aws_organizations_organizational_unit.child : k => ou.id },
  )
  target_ids = merge(local.ou_ids, { root = local.root_id })

  # Flatten {policy => [targets]} into one attachment per (policy, target) pair.
  attachments = merge([
    for p_key, p in var.scps : {
      for t in p.targets : "${p_key}:${t}" => { policy = p_key, target = t }
    }
  ]...)
}

resource "aws_organizations_organizational_unit" "top" {
  for_each  = local.top_level_ous
  name      = each.value.name
  parent_id = local.root_id
  tags      = var.tags
}

resource "aws_organizations_organizational_unit" "child" {
  for_each  = local.child_ous
  name      = each.value.name
  parent_id = aws_organizations_organizational_unit.top[each.value.parent].id
  tags      = var.tags
}

resource "aws_organizations_account" "this" {
  for_each = var.accounts

  name              = each.value.name
  email             = each.value.email
  parent_id         = local.ou_ids[each.value.ou]
  role_name         = "OrganizationAccountAccessRole"
  close_on_deletion = false # never let a `terraform destroy` close a real account
  tags              = merge(var.tags, { AccountKey = each.key })

  lifecycle {
    # AWS does not return role_name after creation; ignore to avoid perpetual diffs.
    ignore_changes  = [role_name]
    prevent_destroy = false
  }
}

resource "aws_organizations_policy" "scp" {
  for_each = var.scps

  name        = each.key
  description = each.value.description
  type        = "SERVICE_CONTROL_POLICY"
  content     = file(each.value.file)
  tags        = var.tags
}

resource "aws_organizations_policy_attachment" "scp" {
  for_each = local.attachments

  policy_id = aws_organizations_policy.scp[each.value.policy].id
  target_id = local.target_ids[each.value.target]
}

resource "aws_organizations_delegated_administrator" "this" {
  for_each = var.delegated_administrators

  service_principal = each.key
  account_id        = aws_organizations_account.this[each.value].id
}
