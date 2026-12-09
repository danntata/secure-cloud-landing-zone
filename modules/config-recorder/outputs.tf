output "recorder_name" {
  description = "Config recorder name."
  value       = aws_config_configuration_recorder.this.name
}
