variable "aws_region" {
  description = "AWS region to deploy the shared services architecture."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Project tag and naming prefix."
  type        = string
  default     = "shared-service-arch"
}

variable "availability_zones" {
  description = "Availability zones in ap-south-1 used across VPCs."
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]
}

variable "shared_vpc_cidr" {
  description = "CIDR block for the Shared Services VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "dev_vpc_cidr" {
  description = "CIDR block for the Development VPC."
  type        = string
  default     = "10.1.0.0/16"
}

variable "prod_vpc_cidr" {
  description = "CIDR block for the Production VPC."
  type        = string
  default     = "10.2.0.0/16"
}

variable "ec2_instance_type" {
  description = "EC2 instance type for all Shared Services, Dev, and Prod instances."
  type        = string
  default     = "t3.micro"
}

variable "enable_ssm_endpoints" {
  description = "Deploy Interface VPC endpoints (ssm, ssmmessages, ec2messages) for NAT-less SSM access in private subnets."
  type        = bool
  default     = true
}

variable "vpn_allowed_cidrs" {
  description = "Source CIDRs allowed to connect to the WireGuard VPN (UDP 51820). Restrict to your DevOps office/home IPs before applying."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "alb_allowed_cidrs" {
  description = "Source CIDRs allowed to access the Production public-facing ALB."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "prod_acm_certificate_arn" {
  description = "Optional ACM certificate ARN for HTTPS (443) on the Production ALB."
  type        = string
  default     = ""
}

variable "db_instance_class" {
  description = "RDS PostgreSQL instance class for Dev and Prod databases."
  type        = string
  default     = "db.t4g.micro"
}

variable "prod_db_multi_az" {
  description = "Enable Multi-AZ for Production RDS PostgreSQL."
  type        = bool
  default     = true
}

variable "prod_db_deletion_protection" {
  description = "Enable deletion protection for Production RDS PostgreSQL."
  type        = bool
  default     = false
}

variable "prod_db_skip_final_snapshot" {
  description = "Skip final snapshot on Production RDS deletion (set false for live production)."
  type        = bool
  default     = true
}
