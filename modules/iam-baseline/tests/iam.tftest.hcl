mock_provider "aws" {
  mock_resource "aws_iam_policy" {
    defaults = { arn = "arn:aws:iam::555555555555:policy/LZ-NetworkAdmin" }
  }
}
variables {
  trusted_principal_arns = ["arn:aws:iam::222222222222:root"]
}
run "network_admin_can_only_create_vpc_and_sg" {
  command = apply
  assert {
    condition = toset(flatten([
      for s in jsondecode(aws_iam_policy.network_admin.policy).Statement : s.Action if s.Sid == "CreateNetworkPrimitives"
    ])) == toset(["ec2:CreateVpc", "ec2:CreateSecurityGroup"])
    error_message = "NetworkAdmin create permissions must be exactly CreateVpc + CreateSecurityGroup."
  }
  assert {
    condition     = !strcontains(aws_iam_policy.network_admin.policy, "\"ec2:*\"") && !strcontains(aws_iam_policy.network_admin.policy, "\"*\",\"Effect\"")
    error_message = "No wildcard actions allowed."
  }
}
run "auditor_cannot_read_data" {
  command = apply
  assert {
    condition     = !contains([for a in aws_iam_role_policy_attachment.auditor : a.policy_arn], "arn:aws:iam::aws:policy/ReadOnlyAccess")
    error_message = "Auditor must not get ReadOnlyAccess (it can read data contents)."
  }
}
run "roles_require_mfa_and_short_sessions" {
  command = apply
  assert {
    condition = alltrue([for r in [aws_iam_role.auditor, aws_iam_role.network_admin] :
    jsondecode(r.assume_role_policy).Statement[0].Condition.Bool["aws:MultiFactorAuthPresent"] == "true"])
    error_message = "Assuming baseline roles must require MFA."
  }
  assert {
    condition     = aws_iam_role.auditor.max_session_duration <= 3600
    error_message = "Sessions capped at 1 hour."
  }
}
run "strong_password_policy" {
  command = apply
  assert {
    condition     = aws_iam_account_password_policy.this.minimum_password_length >= 14 && aws_iam_account_password_policy.this.password_reuse_prevention >= 24
    error_message = "Password policy below CIS benchmark."
  }
}
