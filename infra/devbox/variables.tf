variable "region" {
  type    = string
  default = "us-east-1"
}

variable "profile" {
  description = "AWS CLI profile (SSO)."
  type        = string
  default     = "portfolio"
}

variable "instance_type" {
  description = "g6.xlarge = 1x NVIDIA L4 (sm_89, matches engine/CMakeLists.txt). Use g6.12xlarge for 4x L4."
  type        = string
  default     = "g6.xlarge"
}

variable "availability_zone" {
  description = "AZ for the box. Pick one with g6 capacity; the EBS volume is tied to it."
  type        = string
  default     = "us-east-1a"
}

variable "root_volume_gb" {
  description = "Root EBS size. Persists while the box is stopped (billed as storage)."
  type        = number
  default     = 200
}

variable "ami_ssm_parameter" {
  description = "SSM parameter for the AMI: AWS Deep Learning Base AMI (NVIDIA driver + CUDA, Ubuntu 24.04)."
  type        = string
  default     = "/aws/service/deeplearning/ami/x86_64/base-oss-nvidia-driver-gpu-ubuntu-24.04/latest/ami-id"
}

variable "idle_stop_minutes" {
  description = "Stop the box after this many minutes with average CPU below idle_cpu_percent. 0 disables the alarm."
  type        = number
  default     = 30
}

variable "idle_cpu_percent" {
  type    = number
  default = 5
}

variable "gpu_idle_stop_minutes" {
  description = "On-box check: stop after this many minutes with an idle GPU, no SSM session and low CPU load."
  type        = number
  default     = 45
}
