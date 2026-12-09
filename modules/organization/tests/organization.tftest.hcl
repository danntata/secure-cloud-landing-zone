# Runs fully offline: the AWS provider is mocked, so no account or credentials are needed.
mock_provider "aws" {
  mock_resource "aws_organizations_organization" {
    defaults = {
      id    = "o-mock123456"
      roots = [{ id = "r-mock", arn = "arn:aws:organizations::111111111111:root/o-mock123456/r-mock", name = "Root", policy_types = [] }]
    }
  }
  mock_resource "aws_organizations_policy" {
    defaults = { id = "p-mockpol1" }
  }
}

# Give each mocked OU/account a distinct, format-valid ID so parent links are really tested.
override_resource {
  target = aws_organizations_organizational_unit.top["security"]
  values = { id = "ou-mock-security1" }
}
override_resource {
  target = aws_organizations_organizational_unit.top["workloads"]
  values = { id = "ou-mock-workload1" }
}
override_resource {
  target = aws_organizations_organizational_unit.child["prod"]
  values = { id = "ou-mock-prodprod1" }
}
override_resource {
  target = aws_organizations_organizational_unit.child["nonprod"]
  values = { id = "ou-mock-nonprod01" }
}
override_resource {
  target = aws_organizations_account.this["security"]
  values = { id = "222222222222" }
}
override_resource {
  target = aws_organizations_account.this["log_archive"]
  values = { id = "333333333333" }
}
override_resource {
  target = aws_organizations_account.this["dev"]
  values = { id = "555555555555" }
}

variables {
  organizational_units = {
    security  = { name = "Security", parent = "root" }
    workloads = { name = "Workloads", parent = "root" }
    prod      = { name = "Prod", parent = "workloads" }
    nonprod   = { name = "NonProd", parent = "workloads" }
  }
  accounts = {
    security    = { name = "security", email = "aws+security@example.com", ou = "security" }
    log_archive = { name = "log-archive", email = "aws+logs@example.com", ou = "security" }
    dev         = { name = "workload-dev", email = "aws+dev@example.com", ou = "nonprod" }
  }
  scps = {
    deny-root-user   = { file = "../../policies/scp/deny-root-user.json", description = "root", targets = ["root"] }
    deny-ec2-regions = { file = "../../policies/scp/deny-ec2-unapproved-regions.json", description = "regions", targets = ["workloads", "security"] }
  }
  delegated_administrators = { "cloudtrail.amazonaws.com" = "security" }
}

run "org_is_all_features_with_scps_enabled" {
  command = apply
  assert {
    condition     = aws_organizations_organization.this.feature_set == "ALL"
    error_message = "SCPs require the ALL feature set."
  }
  assert {
    condition     = contains(aws_organizations_organization.this.enabled_policy_types, "SERVICE_CONTROL_POLICY")
    error_message = "SCP policy type must be enabled."
  }
}

run "nested_ou_hierarchy" {
  command = apply
  assert {
    condition     = aws_organizations_organizational_unit.child["prod"].parent_id == aws_organizations_organizational_unit.top["workloads"].id
    error_message = "Prod OU must sit under Workloads."
  }
  assert {
    condition     = aws_organizations_account.this["dev"].parent_id == aws_organizations_organizational_unit.child["nonprod"].id
    error_message = "Dev account must be placed in the NonProd OU."
  }
}

run "accounts_are_never_closed_on_destroy" {
  command = plan
  assert {
    condition     = alltrue([for a in aws_organizations_account.this : a.close_on_deletion == false])
    error_message = "close_on_deletion must be false."
  }
}

run "one_attachment_per_policy_target_pair" {
  command = apply
  assert {
    condition     = length(output.scp_attachments) == 3
    error_message = "Expected 3 SCP attachments (1 root + 2 OUs)."
  }
  assert {
    condition     = aws_organizations_policy_attachment.scp["deny-root-user:root"].target_id == "r-mock"
    error_message = "deny-root-user must attach to the organization root."
  }
}

run "scp_content_is_loaded_from_policy_files" {
  command = plan
  assert {
    condition     = jsondecode(aws_organizations_policy.scp["deny-ec2-regions"].content).Statement[0].Condition.StringNotEquals["aws:RequestedRegion"][0] == "us-east-1"
    error_message = "EC2 region SCP must only allow us-east-1."
  }
}
