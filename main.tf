locals {
  name = "${var.project}-${var.environment}"
  azs  = slice(data.aws_availability_zones.available.names, 0, var.az_count)
}

data "aws_availability_zones" "available" {
  state = "available"
}

# ---------------------------------------------------------------------------
# 1. Network — Multi-AZ VPC with public / private-app / isolated-db tiers
# ---------------------------------------------------------------------------
module "network" {
  source = "./modules/network"

  name                    = local.name
  vpc_cidr                = var.vpc_cidr
  azs                     = local.azs
  single_nat_gateway      = var.single_nat_gateway
  flow_log_retention_days = var.flow_log_retention_days
}

# ---------------------------------------------------------------------------
# 2. Security — chained security groups (ALB -> App -> DB)
# ---------------------------------------------------------------------------
module "security" {
  source = "./modules/security"

  name   = local.name
  vpc_id = module.network.vpc_id
}

# ---------------------------------------------------------------------------
# 3. Database — RDS PostgreSQL in isolated subnets, password in Secrets Manager
# ---------------------------------------------------------------------------
module "database" {
  source = "./modules/database"

  name                  = local.name
  subnet_ids            = module.network.db_subnet_ids
  security_group_id     = module.security.db_sg_id
  engine_version        = var.db_engine_version
  instance_class        = var.db_instance_class
  db_name               = var.db_name
  multi_az              = var.db_multi_az
  backup_retention_days = var.db_backup_retention_days
  deletion_protection   = var.db_deletion_protection
  skip_final_snapshot   = var.db_skip_final_snapshot
}

# ---------------------------------------------------------------------------
# 4. Compute — internet-facing ALB + EC2 Auto Scaling Group in private subnets
# ---------------------------------------------------------------------------
module "compute" {
  source = "./modules/compute"

  name                   = local.name
  project                = var.project
  region                 = var.region
  vpc_id                 = module.network.vpc_id
  public_subnet_ids      = module.network.public_subnet_ids
  app_subnet_ids         = module.network.app_subnet_ids
  alb_sg_id              = module.security.alb_sg_id
  app_sg_id              = module.security.app_sg_id
  app_port               = module.security.app_port
  instance_type          = var.instance_type
  min_size               = var.asg_min_size
  max_size               = var.asg_max_size
  desired_capacity       = var.asg_desired_capacity
  cpu_target_utilization = var.cpu_target_utilization
  acm_certificate_arn    = var.acm_certificate_arn
  log_retention_days     = var.app_log_retention_days

  db_host       = module.database.address
  db_port       = module.database.port
  db_name       = module.database.db_name
  db_secret_arn = module.database.master_user_secret_arn
}

# ---------------------------------------------------------------------------
# 5. Observability & FinOps — CloudWatch alarms, dashboard, SNS, AWS Budget
# ---------------------------------------------------------------------------
module "observability" {
  source = "./modules/observability"

  name               = local.name
  project            = var.project
  region             = var.region
  alert_email        = var.alert_email
  monthly_budget_usd = var.monthly_budget_usd
  alb_arn_suffix     = module.compute.alb_arn_suffix
  tg_arn_suffix      = module.compute.tg_arn_suffix
  asg_name           = module.compute.asg_name
  db_instance_id     = module.database.instance_id
}
