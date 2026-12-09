mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::444444444444:role/LZ-ConfigAggregator" }
  }
}
run "aggregates_all_regions_of_the_org" {
  command = apply
  assert {
    condition     = aws_config_configuration_aggregator.org.organization_aggregation_source[0].all_regions
    error_message = "Aggregator must cover all regions."
  }
}
run "baseline_rules_deployed" {
  command = apply
  assert {
    condition     = length(aws_config_organization_managed_rule.this) == 9
    error_message = "Expected 9 organization Config rules."
  }
  assert {
    condition     = jsondecode(aws_config_organization_managed_rule.this["access-keys-rotated"].input_parameters).maxAccessKeyAge == "90"
    error_message = "Access keys must rotate within 90 days."
  }
}
