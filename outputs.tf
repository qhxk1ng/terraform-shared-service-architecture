output "shared_services_vpc_id" {
  description = "Shared Services VPC ID."
  value       = module.shared_vpc.vpc_id
}

output "shared_services_instances" {
  description = "Shared Services EC2 instance IDs and IPs (VPN, Prometheus, DNS)."
  value = {
    vpn = {
      instance_id = module.shared_services.vpn_instance_id
      public_ip   = module.shared_services.vpn_public_ip
      private_ip  = module.shared_services.vpn_private_ip
    }
    prometheus = {
      instance_id = module.shared_services.prometheus_instance_id
      private_ip  = module.shared_services.prometheus_private_ip
    }
    dns = {
      instance_id = module.shared_services.dns_instance_id
      private_ip  = module.shared_services.dns_private_ip
    }
  }
}

output "vpc_peering_ids" {
  description = "VPC peering connection IDs."
  value = {
    shared_to_dev  = aws_vpc_peering_connection.shared_to_dev.id
    shared_to_prod = aws_vpc_peering_connection.shared_to_prod.id
  }
}

output "dev_environment" {
  description = "Development VPC, EC2, and RDS outputs."
  value = {
    vpc_id               = module.dev_vpc.vpc_id
    instance_ids         = module.dev.instance_ids
    instance_private_ips = module.dev.instance_private_ips
    db_endpoint          = module.dev.db_endpoint
    db_secret_arn        = module.dev.db_secret_arn
  }
}

output "prod_environment" {
  description = "Production VPC, Public ALB, EC2, and RDS outputs."
  value = {
    vpc_id               = module.prod_vpc.vpc_id
    alb_dns_name         = module.prod.alb_dns_name
    instance_ids         = module.prod.instance_ids
    instance_private_ips = module.prod.instance_private_ips
    db_endpoint          = module.prod.db_endpoint
    db_secret_arn        = module.prod.db_secret_arn
  }
}
