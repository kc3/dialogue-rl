output "instance_id" {
  value = aws_instance.devbox.id
}

output "connect" {
  value = "aws ssm start-session --profile ${var.profile} --region ${var.region} --target ${aws_instance.devbox.id}"
}
