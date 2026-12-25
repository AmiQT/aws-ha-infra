variable "name" {
  description = "Name prefix for resources."
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block (a /16 is expected; subnets are /24)."
  type        = string
}

variable "azs" {
  description = "Availability Zones to span."
  type        = list(string)
}

variable "single_nat_gateway" {
  description = "Use one shared NAT Gateway instead of one per AZ."
  type        = bool
}

variable "flow_log_retention_days" {
  description = "CloudWatch Logs retention for VPC Flow Logs."
  type        = number
}
