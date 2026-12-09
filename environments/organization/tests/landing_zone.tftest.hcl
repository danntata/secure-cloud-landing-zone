# Integration test of the whole landing zone across 4 mocked accounts.
mock_provider "aws" {
  alias = "management"
  mock_resource "aws_organizations_organization" {
    defaults = {
      id    = "o-mock123456"
      roots = [{ id = "r-mock", arn = "arn:aws:organizations::111111111111:root/o-mock123456/r-mock", name = "Root", policy_types = [] }]
    }
  }
  mock_resource "aws_organizations_policy" {
    defaults = { id = "p-mockpol1" }
  }
  mock_resource "aws_organizations_organizational_unit" {
    defaults = { id = "ou-mock-abcdefgh" }
  }
  mock_resource "aws_organizations_account" {
    defaults = { id = "999999999999" }
  }
}
mock_provider "aws" {
  alias = "log_archive"
  mock_data "aws_caller_identity" {
    defaults = { account_id = "333333333333" }
  }
  mock_resource "aws_s3_bucket" {
    defaults = { arn = "arn:aws:s3:::example-lz-org-log-archive" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:333333333333:key/mock" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::333333333333:role/mock" }
  }
}
mock_provider "aws" {
  alias = "security"
  mock_data "aws_caller_identity" {
    defaults = { account_id = "222222222222" }
  }
  mock_data "aws_region" {
    defaults = { region = "us-east-1", name = "us-east-1" }
  }
  mock_resource "aws_cloudwatch_log_group" {
    defaults = { arn = "arn:aws:logs:us-east-1:222222222222:log-group:/aws/cloudtrail/org-trail" }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::222222222222:role/mock" }
  }
  mock_resource "aws_sns_topic" {
    defaults = { arn = "arn:aws:sns:us-east-1:222222222222:lz-security-alerts" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:222222222222:key/mock" }
  }
}
mock_provider "aws" {
  alias = "audit"
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::444444444444:role/mock" }
  }
  mock_resource "aws_iam_policy" {
    defaults = { arn = "arn:aws:iam::444444444444:policy/mock" }
  }
}

variables {
  management_account_id = "111111111111"
  log_bucket_name       = "example-lz-org-log-archive"
  account_emails = {
    security = "aws+security@example.com", log_archive = "aws+log-archive@example.com"
    audit    = "aws+audit@example.com", workload_dev = "aws+dev@example.com", workload_prd = "aws+prod@example.com"
  }
  account_ids = {
    security     = "222222222222", log_archive = "333333333333", audit = "444444444444"
    workload_dev = "555555555555", workload_prd = "666666666666"
  }
}

# Stage 1 of the documented two-stage deploy must plan cleanly on its own.
run "stage1_organization_only" {
  command = plan
  plan_options {
    target = [module.organization]
  }
}

run "full_landing_zone" {
  command = apply
  assert {
    condition     = contains(output.scp_attachments, "deny-ec2-unapproved-regions:workloads")
    error_message = "Region guardrail must be attached to the Workloads OU."
  }
  assert {
    condition     = output.log_bucket == "example-lz-org-log-archive"
    error_message = "Trail must write to the central log archive."
  }
  assert {
    condition     = length(output.cis_alarms) == 7 && length(output.config_rules) == 9
    error_message = "Detective controls missing."
  }
}
