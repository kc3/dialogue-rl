# GPU dev box: one EC2 instance, no inbound ports, reached through SSM Session Manager.

data "aws_ssm_parameter" "ami" {
  name = var.ami_ssm_parameter
}

data "aws_vpc" "default" {
  default = true
}

data "aws_subnet" "default" {
  vpc_id            = data.aws_vpc.default.id
  availability_zone = var.availability_zone
  default_for_az    = true
}

# No ingress rules: all access goes through SSM. Egress is open for apt, pip, git, S3.
resource "aws_security_group" "devbox" {
  name        = "dialogue-rl-devbox"
  description = "dialogue-rl dev box: egress only, access via SSM"
  vpc_id      = data.aws_vpc.default.id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

data "aws_iam_policy_document" "assume_ec2" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "devbox" {
  name               = "dialogue-rl-devbox"
  assume_role_policy = data.aws_iam_policy_document.assume_ec2.json
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.devbox.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "devbox" {
  name = "dialogue-rl-devbox"
  role = aws_iam_role.devbox.name
}

resource "aws_instance" "devbox" {
  ami                    = data.aws_ssm_parameter.ami.insecure_value
  instance_type          = var.instance_type
  subnet_id              = data.aws_subnet.default.id
  vpc_security_group_ids = [aws_security_group.devbox.id]
  iam_instance_profile   = aws_iam_instance_profile.devbox.name

  # Stop (not terminate) on OS shutdown, so `sudo shutdown now` keeps the disk.
  instance_initiated_shutdown_behavior = "stop"

  metadata_options {
    http_tokens = "required" # IMDSv2 only
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_gb
    encrypted             = true
    delete_on_termination = true

    # Set explicitly: changes to the provider's default_tags don't reliably
    # reach the root volume, and it's what bills while the box is stopped.
    tags = {
      Name    = "dialogue-rl-devbox-root"
      project = "dialogue-rl"
    }
  }

  user_data = file("${path.module}/user_data.sh")

  tags = {
    Name = "dialogue-rl-devbox"
  }

  lifecycle {
    # A newer AMI or edited user data must not replace the box and wipe its disk.
    ignore_changes = [ami, user_data]
  }
}

# AWS creates the primary network interface with the instance, so default_tags
# miss it. Public IPv4 charges are billed against it.
resource "aws_ec2_tag" "devbox_eni_project" {
  resource_id = aws_instance.devbox.primary_network_interface_id
  key         = "project"
  value       = "dialogue-rl"
}

# Backstop for a forgotten box: stop it after a stretch of low CPU.
# CPU only: GPU metrics need the CloudWatch agent. A GPU-bound job still keeps
# a CPU core busy feeding it, so this rarely stops a running training job.
resource "aws_cloudwatch_metric_alarm" "idle_stop" {
  count = var.idle_stop_minutes > 0 ? 1 : 0

  alarm_name          = "dialogue-rl-devbox-idle-stop"
  alarm_description   = "Stop the dev box after ${var.idle_stop_minutes} min below ${var.idle_cpu_percent}% CPU."
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { InstanceId = aws_instance.devbox.id }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = ceil(var.idle_stop_minutes / 5)
  threshold           = var.idle_cpu_percent
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = ["arn:aws:automate:${var.region}:ec2:stop"]
}
