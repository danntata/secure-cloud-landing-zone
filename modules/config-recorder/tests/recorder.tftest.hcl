mock_provider "aws" {
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::555555555555:role/LZ-ConfigRecorder" }
  }
}
variables {
  s3_bucket_name = "lz-org-logs-test"
  s3_kms_key_arn = "arn:aws:kms:us-east-1:333333333333:key/mock"
}
run "records_everything_and_is_enabled" {
  command = apply
  assert {
    condition     = aws_config_configuration_recorder.this.recording_group[0].all_supported
    error_message = "Recorder must record all supported resource types."
  }
  assert {
    condition     = aws_config_configuration_recorder_status.this.is_enabled
    error_message = "Recorder must be switched on."
  }
  assert {
    condition     = aws_config_delivery_channel.this.s3_bucket_name == var.s3_bucket_name
    error_message = "Delivery must go to the central log archive."
  }
}
