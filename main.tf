data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

data "aws_rds_engine_version" "postgres" {
  engine             = "postgres"
  preferred_versions = ["16.12", "16.11", "16.10", "17.4", "18.3"]
}

# --- 1. VPC Layer ---

module "shared_vpc" {
  source = "./modules/vpc"

  name                     = "shared-services"
  vpc_cidr                 = var.shared_vpc_cidr
  availability_zones       = var.availability_zones
  public_subnet_cidrs      = ["10.0.1.0/24"]
  private_app_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24"]
  create_igw               = true
  enable_s3_endpoint       = true
  enable_ssm_endpoints     = var.enable_ssm_endpoints

  tags = {
    Environment = "shared"
  }
}

module "dev_vpc" {
  source = "./modules/vpc"

  name                     = "dev"
  vpc_cidr                 = var.dev_vpc_cidr
  availability_zones       = var.availability_zones
  private_app_subnet_cidrs = ["10.1.10.0/24", "10.1.11.0/24"]
  private_db_subnet_cidrs  = ["10.1.20.0/24", "10.1.21.0/24"]
  create_igw               = false
  enable_s3_endpoint       = true
  enable_ssm_endpoints     = var.enable_ssm_endpoints

  tags = {
    Environment = "dev"
  }
}

module "prod_vpc" {
  source = "./modules/vpc"

  name                     = "prod"
  vpc_cidr                 = var.prod_vpc_cidr
  availability_zones       = var.availability_zones
  public_subnet_cidrs      = ["10.2.1.0/24", "10.2.2.0/24"]
  private_app_subnet_cidrs = ["10.2.10.0/24", "10.2.11.0/24"]
  private_db_subnet_cidrs  = ["10.2.20.0/24", "10.2.21.0/24"]
  create_igw               = true
  enable_s3_endpoint       = true
  enable_ssm_endpoints     = var.enable_ssm_endpoints

  tags = {
    Environment = "prod"
  }
}

# --- 2. Hub-and-Spoke VPC Peering (Shared <-> Dev, Shared <-> Prod) ---

resource "aws_vpc_peering_connection" "shared_to_dev" {
  vpc_id      = module.shared_vpc.vpc_id
  peer_vpc_id = module.dev_vpc.vpc_id
  auto_accept = true

  accepter {
    allow_remote_vpc_dns_resolution = true
  }

  requester {
    allow_remote_vpc_dns_resolution = true
  }

  tags = {
    Name = "shared-to-dev-peering"
  }
}

resource "aws_vpc_peering_connection" "shared_to_prod" {
  vpc_id      = module.shared_vpc.vpc_id
  peer_vpc_id = module.prod_vpc.vpc_id
  auto_accept = true

  accepter {
    allow_remote_vpc_dns_resolution = true
  }

  requester {
    allow_remote_vpc_dns_resolution = true
  }

  tags = {
    Name = "shared-to-prod-peering"
  }
}

locals {
  peering_routes = {
    shared_public_to_dev = {
      route_table_id = module.shared_vpc.public_route_table_id
      cidr           = var.dev_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_dev.id
    }
    shared_private_to_dev = {
      route_table_id = module.shared_vpc.private_app_route_table_id
      cidr           = var.dev_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_dev.id
    }
    dev_app_to_shared = {
      route_table_id = module.dev_vpc.private_app_route_table_id
      cidr           = var.shared_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_dev.id
    }
    dev_db_to_shared = {
      route_table_id = module.dev_vpc.private_db_route_table_id
      cidr           = var.shared_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_dev.id
    }
    shared_public_to_prod = {
      route_table_id = module.shared_vpc.public_route_table_id
      cidr           = var.prod_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_prod.id
    }
    shared_private_to_prod = {
      route_table_id = module.shared_vpc.private_app_route_table_id
      cidr           = var.prod_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_prod.id
    }
    prod_public_to_shared = {
      route_table_id = module.prod_vpc.public_route_table_id
      cidr           = var.shared_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_prod.id
    }
    prod_app_to_shared = {
      route_table_id = module.prod_vpc.private_app_route_table_id
      cidr           = var.shared_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_prod.id
    }
    prod_db_to_shared = {
      route_table_id = module.prod_vpc.private_db_route_table_id
      cidr           = var.shared_vpc_cidr
      peering_id     = aws_vpc_peering_connection.shared_to_prod.id
    }
  }
}

resource "aws_route" "peering" {
  for_each = local.peering_routes

  route_table_id            = each.value.route_table_id
  destination_cidr_block    = each.value.cidr
  vpc_peering_connection_id = each.value.peering_id
}

# --- 3. Workload Environments (Dev: 1 EC2 + RDS, Prod: 2 EC2 + Public ALB + RDS) ---

module "dev" {
  source = "./modules/workload"

  environment            = "dev"
  vpc_id                 = module.dev_vpc.vpc_id
  vpc_cidr               = module.dev_vpc.vpc_cidr
  shared_vpc_cidr        = module.shared_vpc.vpc_cidr
  private_app_subnet_ids = module.dev_vpc.private_app_subnet_ids
  private_db_subnet_ids  = module.dev_vpc.private_db_subnet_ids
  ami_id                 = data.aws_ssm_parameter.al2023_ami.value
  instance_type          = var.ec2_instance_type
  instance_count         = 1
  enable_alb             = false
  db_engine_version      = data.aws_rds_engine_version.postgres.version
  db_instance_class      = var.db_instance_class
  db_name                = "devdb"
  db_multi_az            = false
  db_deletion_protection = false
  db_skip_final_snapshot = true

  tags = {
    Environment = "dev"
  }
}

module "prod" {
  source = "./modules/workload"

  environment            = "prod"
  vpc_id                 = module.prod_vpc.vpc_id
  vpc_cidr               = module.prod_vpc.vpc_cidr
  shared_vpc_cidr        = module.shared_vpc.vpc_cidr
  public_subnet_ids      = module.prod_vpc.public_subnet_ids
  private_app_subnet_ids = module.prod_vpc.private_app_subnet_ids
  private_db_subnet_ids  = module.prod_vpc.private_db_subnet_ids
  ami_id                 = data.aws_ssm_parameter.al2023_ami.value
  instance_type          = var.ec2_instance_type
  instance_count         = 2
  enable_alb             = true
  alb_allowed_cidrs      = var.alb_allowed_cidrs
  acm_certificate_arn    = var.prod_acm_certificate_arn
  db_engine_version      = data.aws_rds_engine_version.postgres.version
  db_instance_class      = var.db_instance_class
  db_name                = "proddb"
  db_multi_az            = var.prod_db_multi_az
  db_deletion_protection = var.prod_db_deletion_protection
  db_skip_final_snapshot = var.prod_db_skip_final_snapshot

  tags = {
    Environment = "prod"
  }
}

# --- 4. Shared Services (3 EC2s: VPN/Bastion, Prometheus, Central DNS) ---

module "shared_services" {
  source = "./modules/shared_services"

  vpc_id             = module.shared_vpc.vpc_id
  shared_vpc_cidr    = module.shared_vpc.vpc_cidr
  dev_vpc_cidr       = module.dev_vpc.vpc_cidr
  prod_vpc_cidr      = module.prod_vpc.vpc_cidr
  public_subnet_id   = module.shared_vpc.public_subnet_ids[0]
  private_subnet_ids = module.shared_vpc.private_app_subnet_ids
  ami_id             = data.aws_ssm_parameter.al2023_ami.value
  instance_type      = var.ec2_instance_type
  vpn_allowed_cidrs  = var.vpn_allowed_cidrs

  internal_dns_records = {
    "dev-app-1.dev.internal"   = module.dev.instance_private_ips[0]
    "prod-app-1.prod.internal" = module.prod.instance_private_ips[0]
    "prod-app-2.prod.internal" = module.prod.instance_private_ips[1]
  }

  tags = {
    Environment = "shared"
  }
}
