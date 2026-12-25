# ---------------------------------------------------------------------------
# General
# ---------------------------------------------------------------------------
variable "project" {
  description = "Project name, used as a prefix for every resource."
  type        = string
  default     = "aws-ha"
}

variable "environment" {
  description = "Environment name (dev / staging / prod)."
  type        = string
  default     = "dev"
}

variable "region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "ap-southeast-1"
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------
variable "vpc_cidr" {
  description = "CIDR block for the VPC. Subnets are carved out as /24s."
  type        = string
  default     = "10.20.0.0/16"
}

variable "az_count" {
  description = "Number of Availability Zones to span (2 or 3)."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3 for a highly-available design."
  }
}

variable "single_nat_gateway" {
  description = "true = one shared NAT Gateway (cheap, sandbox). false = one NAT per AZ (production HA)."
  type        = bool
  default     = true
}

variable "flow_log_retention_days" {
  description = "Retention for VPC Flow Logs in CloudWatch Logs."
  type        = number
  default     = 14
}

# ---------------------------------------------------------------------------
# Compute
# ---------------------------------------------------------------------------
variable "instance_type" {
  description = "EC2 instance type for the app tier."
  type        = string
  default     = "t3.micro"
}

variable "asg_min_size" {
  description = "Minimum number of instances in the Auto Scaling Group."
  type        = number
  default     = 2
}

variable "asg_max_size" {
  description = "Maximum number of instances in the Auto Scaling Group."
  type        = number
  default     = 4
}

variable "asg_desired_capacity" {
  description = "Initial desired capacity (scaling policy takes over after creation)."
  type        = number
  default     = 2
}

variable "cpu_target_utilization" {
  description = "Target average CPU % for the target-tracking scaling policy."
  type        = number
  default     = 50
}

variable "acm_certificate_arn" {
  description = "Optional ACM certificate ARN. When set, the ALB serves HTTPS and redirects HTTP -> HTTPS."
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Database
# ---------------------------------------------------------------------------
variable "db_engine_version" {
  description = "PostgreSQL engine version."
  type        = string
  default     = "16"
}

variable "db_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t4g.micro"
}

variable "db_name" {
  description = "Initial database name (alphanumeric/underscore only)."
  type        = string
  default     = "awsha"
}

variable "db_multi_az" {
  description = "Enable RDS Multi-AZ standby (synchronous replica in another AZ). Doubles DB cost."
  type        = bool
  default     = false
}

variable "db_backup_retention_days" {
  description = "Automated backup retention (enables point-in-time recovery)."
  type        = number
  default     = 7
}

variable "db_deletion_protection" {
  description = "Protect the DB from accidental deletion. Set true for prod."
  type        = bool
  default     = false
}

variable "db_skip_final_snapshot" {
  description = "Skip the final snapshot on destroy. true is convenient for sandboxes only."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# Observability & FinOps
# ---------------------------------------------------------------------------
variable "alert_email" {
  description = "Email subscribed to the SNS alert topic (confirm the subscription email). Empty = no subscription."
  type        = string
  default     = ""
}

variable "monthly_budget_usd" {
  description = "Monthly AWS Budget limit in USD. Alerts at 80% actual and 100% forecasted."
  type        = number
  default     = 30
}
