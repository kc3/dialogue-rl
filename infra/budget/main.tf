# Cost budgets with email alerts: one for the whole project, one per month. Kept apart from devbox/
# so that destroying the dev box doesn't remove the alerts.

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Bucket, region and profile come from backend.hcl (copy backend.hcl.example).
  backend "s3" {
    key          = "budget/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region  = var.region
  profile = var.profile

  default_tags {
    tags = {
      project   = "dialogue-rl"
      ManagedBy = "terraform"
    }
  }
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "profile" {
  type    = string
  default = "portfolio"
}

variable "project_limit_usd" {
  description = "Limit for the whole project."
  type        = number
  default     = 500
}

variable "project_start" {
  type    = string
  default = "2026-12-10_00:00"
}

variable "project_end" {
  description = "AWS deletes the project budget after this date; extend it if the project runs longer."
  type        = string
  default     = "2027-06-30_00:00"
}

variable "monthly_limit_usd" {
  description = "Monthly guardrail, to catch a runaway month early."
  type        = number
  default     = 200
}

variable "alert_emails" {
  description = "Addresses that receive the alerts. Set in terraform.tfvars (git-ignored)."
  type        = list(string)

  validation {
    condition     = length(var.alert_emails) > 0
    error_message = "Set at least one alert email address."
  }
}

locals {
  # Alert thresholds are percentages of each budget's limit.
  budgets = {
    total = {
      name      = "dialogue-rl-total"
      limit     = var.project_limit_usd
      time_unit = "CUSTOM"
      start     = var.project_start
      end       = var.project_end
      alerts = [
        { type = "ACTUAL", threshold = 50 },
        { type = "ACTUAL", threshold = 80 },
        { type = "ACTUAL", threshold = 100 },
      ]
    }
    monthly = {
      name      = "dialogue-rl-monthly"
      limit     = var.monthly_limit_usd
      time_unit = "MONTHLY"
      start     = null
      end       = null
      alerts = [
        { type = "ACTUAL", threshold = 80 },
        { type = "FORECASTED", threshold = 100 },
      ]
    }
  }
}

resource "aws_budgets_budget" "this" {
  for_each = local.budgets

  name              = each.value.name
  budget_type       = "COST"
  limit_amount      = tostring(each.value.limit)
  limit_unit        = "USD"
  time_unit         = each.value.time_unit
  time_period_start = each.value.start
  time_period_end   = each.value.end

  # Needs "project" active as a cost allocation tag.
  cost_filter {
    name   = "TagKeyValue"
    values = ["user:project$dialogue-rl"]
  }

  # Count real usage: credits and refunds would otherwise hide spend.
  cost_types {
    include_credit = false
    include_refund = false
  }

  dynamic "notification" {
    for_each = each.value.alerts
    content {
      notification_type          = notification.value.type
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value.threshold
      threshold_type             = "PERCENTAGE"
      subscriber_email_addresses = var.alert_emails
    }
  }
}
