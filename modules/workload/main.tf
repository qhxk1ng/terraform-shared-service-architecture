locals {
  has_https = var.enable_alb && var.acm_certificate_arn != ""
}

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ssm" {
  name               = "${var.environment}-ec2-ssm-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ssm" {
  name = "${var.environment}-ec2-ssm-profile"
  role = aws_iam_role.ssm.name
}

# --- Public-Facing Application Load Balancer (Optional) ---

resource "aws_security_group" "alb" {
  count = var.enable_alb ? 1 : 0

  name        = "${var.environment}-alb-sg"
  description = "Security group for ${var.environment} public-facing ALB"
  vpc_id      = var.vpc_id

  ingress {
    description = "HTTP from public clients"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = var.alb_allowed_cidrs
  }

  dynamic "ingress" {
    for_each = local.has_https ? [1] : []
    content {
      description = "HTTPS from public clients"
      from_port   = 443
      to_port     = 443
      protocol    = "tcp"
      cidr_blocks = var.alb_allowed_cidrs
    }
  }

  egress {
    description = "Forward traffic to application tier"
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = merge(var.tags, {
    Name = "${var.environment}-alb-sg"
  })
}

resource "aws_lb" "this" {
  count = var.enable_alb ? 1 : 0

  name                       = "${var.environment}-public-alb"
  internal                   = false
  load_balancer_type         = "application"
  security_groups            = [aws_security_group.alb[0].id]
  subnets                    = var.public_subnet_ids
  drop_invalid_header_fields = true

  tags = merge(var.tags, {
    Name = "${var.environment}-public-alb"
  })
}

resource "aws_lb_target_group" "app" {
  count = var.enable_alb ? 1 : 0

  name     = "${var.environment}-app-tg"
  port     = var.app_port
  protocol = "HTTP"
  vpc_id   = var.vpc_id

  health_check {
    enabled             = true
    path                = "/"
    port                = "traffic-port"
    protocol            = "HTTP"
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 5
    matcher             = "200-399"
  }

  tags = merge(var.tags, {
    Name = "${var.environment}-app-tg"
  })
}

resource "aws_lb_listener" "http" {
  count = var.enable_alb ? 1 : 0

  load_balancer_arn = aws_lb.this[0].arn
  port              = 80
  protocol          = "HTTP"

  dynamic "default_action" {
    for_each = local.has_https ? [1] : []
    content {
      type = "redirect"
      redirect {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }
  }

  dynamic "default_action" {
    for_each = local.has_https ? [] : [1]
    content {
      type             = "forward"
      target_group_arn = aws_lb_target_group.app[0].arn
    }
  }
}

resource "aws_lb_listener" "https" {
  count = local.has_https ? 1 : 0

  load_balancer_arn = aws_lb.this[0].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app[0].arn
  }
}

# --- Application EC2 Tier ---

resource "aws_security_group" "app" {
  name        = "${var.environment}-app-sg"
  description = "Security group for ${var.environment} application EC2 instances"
  vpc_id      = var.vpc_id

  dynamic "ingress" {
    for_each = var.enable_alb ? [1] : []
    content {
      description     = "HTTP from public ALB"
      from_port       = var.app_port
      to_port         = var.app_port
      protocol        = "tcp"
      security_groups = [aws_security_group.alb[0].id]
    }
  }

  ingress {
    description = "Application port access from Shared Services VPC (VPN/Bastion)"
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = [var.shared_vpc_cidr]
  }

  ingress {
    description = "Node exporter metrics from Shared Services Prometheus"
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    cidr_blocks = [var.shared_vpc_cidr]
  }

  egress {
    description = "Allow access within workload VPC and to Shared Services VPC"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.vpc_cidr, var.shared_vpc_cidr]
  }

  tags = merge(var.tags, {
    Name = "${var.environment}-app-sg"
  })
}

resource "aws_instance" "app" {
  count = var.instance_count

  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = element(var.private_app_subnet_ids, count.index)
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = aws_iam_instance_profile.ssm.name

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  user_data = <<-EOT
#!/bin/bash
set -euxo pipefail
hostnamectl set-hostname ${var.environment}-app-${count.index + 1}
  EOT

  tags = merge(var.tags, {
    Name = "${var.environment}-app-${count.index + 1}"
    Role = "app-docker"
  })
}

resource "aws_lb_target_group_attachment" "app" {
  count = var.enable_alb ? var.instance_count : 0

  target_group_arn = aws_lb_target_group.app[0].arn
  target_id        = aws_instance.app[count.index].id
  port             = var.app_port
}

# --- Private Database Tier (RDS PostgreSQL) ---

resource "aws_security_group" "db" {
  name        = "${var.environment}-db-sg"
  description = "Security group for ${var.environment} RDS PostgreSQL"
  vpc_id      = var.vpc_id

  ingress {
    description     = "PostgreSQL from ${var.environment} application instances"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
  }

  dynamic "ingress" {
    for_each = var.allow_db_from_shared_services ? [1] : []
    content {
      description = "PostgreSQL admin access from Shared Services VPC (VPN/Bastion)"
      from_port   = 5432
      to_port     = 5432
      protocol    = "tcp"
      cidr_blocks = [var.shared_vpc_cidr]
    }
  }

  tags = merge(var.tags, {
    Name = "${var.environment}-db-sg"
  })
}

resource "aws_db_subnet_group" "this" {
  name       = "${var.environment}-db-subnet-group"
  subnet_ids = var.private_db_subnet_ids

  tags = merge(var.tags, {
    Name = "${var.environment}-db-subnet-group"
  })
}

resource "aws_db_instance" "this" {
  identifier                  = "${var.environment}-postgres"
  engine                      = "postgres"
  engine_version              = var.db_engine_version
  instance_class              = var.db_instance_class
  allocated_storage           = var.db_allocated_storage
  storage_type                = "gp3"
  storage_encrypted           = true
  db_name                     = var.db_name
  username                    = var.db_username
  manage_master_user_password = true
  db_subnet_group_name        = aws_db_subnet_group.this.name
  vpc_security_group_ids      = [aws_security_group.db.id]
  multi_az                    = var.db_multi_az
  publicly_accessible         = false
  backup_retention_period     = var.db_multi_az ? 7 : 1
  deletion_protection         = var.db_deletion_protection
  skip_final_snapshot         = var.db_skip_final_snapshot
  final_snapshot_identifier   = var.db_skip_final_snapshot ? null : "${var.environment}-postgres-final-snapshot"
  auto_minor_version_upgrade  = true

  tags = merge(var.tags, {
    Name = "${var.environment}-postgres"
  })
}
