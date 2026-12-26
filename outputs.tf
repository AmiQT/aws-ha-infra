output "app_url" {
  description = "Public URL of the application (via the ALB)."
  value       = var.acm_certificate_arn == "" ? "http://${module.compute.alb_dns_name}" : "https://${module.compute.alb_dns_name}"
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.network.vpc_id
}

output "nat_public_ips" {
  description = "Egress IPs of the NAT Gateway(s) — useful for third-party allow-lists."
  value       = module.network.nat_public_ips
}

output "asg_name" {
  description = "Auto Scaling Group name."
  value       = module.compute.asg_name
}

output "db_endpoint" {
  description = "RDS endpoint (private — reachable only from the app tier)."
  value       = "${module.database.address}:${module.database.port}"
}

output "db_secret_arn" {
  description = "Secrets Manager ARN holding the RDS master credentials (managed & rotated by RDS)."
  value       = module.database.master_user_secret_arn
}

output "sns_topic_arn" {
  description = "SNS topic receiving CloudWatch alarms."
  value       = module.observability.sns_topic_arn
}

output "dashboard_url" {
  description = "CloudWatch dashboard URL."
  value       = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#dashboards:name=${module.observability.dashboard_name}"
}

output "app_log_group" {
  description = "CloudWatch Log Group receiving application logs."
  value       = module.compute.app_log_group_name
}

output "ssm_connect_hint" {
  description = "How to shell into an app instance without SSH."
  value       = "aws ec2 describe-instances --filters Name=tag:aws:autoscaling:groupName,Values=${module.compute.asg_name} Name=instance-state-name,Values=running --query 'Reservations[].Instances[].InstanceId' --output text  ->  aws ssm start-session --target <instance-id>"
}
