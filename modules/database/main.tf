# ---------------------------------------------------------------------------
# RDS PostgreSQL — isolated subnets, encrypted, password managed by
# Secrets Manager (RDS creates + rotates it; Terraform never sees it).
# ---------------------------------------------------------------------------

resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-db-subnets"
  subnet_ids = var.subnet_ids
  tags       = { Name = "${var.name}-db-subnets" }
}

resource "aws_db_parameter_group" "this" {
  name   = "${var.name}-pg${split(".", var.engine_version)[0]}"
  family = "postgres${split(".", var.engine_version)[0]}"

  # Reject non-TLS connections.
  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  # Log queries slower than 500 ms — first stop when "the DB is slow".
  parameter {
    name  = "log_min_duration_statement"
    value = "500"
  }

  parameter {
    name  = "log_connections"
    value = "1"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_db_instance" "this" {
  identifier     = "${var.name}-postgres"
  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  db_name  = var.db_name
  username = "awsha_admin"

  # No password in code, tfvars, or state: RDS stores it in Secrets Manager.
  manage_master_user_password = true

  # Storage: encrypted gp3 with autoscaling headroom.
  allocated_storage     = 20
  max_allocated_storage = 50
  storage_type          = "gp3"
  storage_encrypted     = true

  # Network: private only.
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [var.security_group_id]
  publicly_accessible    = false
  port                   = 5432

  # Availability & recovery.
  multi_az                  = var.multi_az
  backup_retention_period   = var.backup_retention_days # enables PITR
  backup_window             = "18:00-19:00"             # UTC = 02:00-03:00 MYT
  maintenance_window        = "sun:19:30-sun:20:30"     # UTC, after backups
  copy_tags_to_snapshot     = true
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name}-postgres-final"

  parameter_group_name            = aws_db_parameter_group.this.name
  auto_minor_version_upgrade      = true
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  tags = { Name = "${var.name}-postgres" }
}
