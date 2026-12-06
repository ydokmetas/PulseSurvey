variable "db_instance_class" {
  description = "RDS MySQL instance class."
  type        = string
  default     = "db.t4g.micro"
}

resource "aws_db_subnet_group" "app" {
  name       = "pulsesurvey"
  subnet_ids = [for subnet in aws_subnet.private : subnet.id]
}

resource "aws_security_group" "mysql" {
  name        = "pulsesurvey-mysql"
  description = "Private MySQL access from PulseSurvey workloads"
  vpc_id      = aws_vpc.app.id
}

resource "aws_db_instance" "mysql" {
  identifier               = "pulsesurvey"
  engine                   = "mysql"
  engine_version           = "8.4"
  engine_lifecycle_support = "open-source-rds-extended-support-disabled"
  instance_class           = var.db_instance_class
  db_name                  = "pulsesurvey_db"
  username                 = "pulsesurvey_admin"

  allocated_storage = 20
  storage_type      = "gp3"
  storage_encrypted = true

  db_subnet_group_name   = aws_db_subnet_group.app.name
  vpc_security_group_ids = [aws_security_group.mysql.id]
  publicly_accessible    = false
  multi_az               = false

  manage_master_user_password = true
  auto_minor_version_upgrade  = true

  # The demo database and its data are disposable.
  backup_retention_period  = 0
  delete_automated_backups = true
  deletion_protection      = false
  skip_final_snapshot      = true
}
