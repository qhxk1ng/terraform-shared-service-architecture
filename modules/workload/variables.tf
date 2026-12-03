variable "environment" {
  description = "Environment name (e.g., dev, prod)."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID for this workload environment."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block of this workload VPC."
  type        = string
}

variable "shared_vpc_cidr" {
  description = "CIDR block of the Shared Services VPC."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnet IDs (required when enable_alb is true)."
  type        = list(string)
  default     = []
}

variable "private_app_subnet_ids" {
  description = "Private application subnet IDs for EC2 instances."
  type        = list(string)
}

variable "private_db_subnet_ids" {
  description = "Private database subnet IDs for the RDS subnet group."
  type        = list(string)
}

variable "ami_id" {
  description = "Amazon Linux 2023 AMI ID."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
  default     = "t3.micro"
}

variable "instance_count" {
  description = "Number of EC2 application instances to launch."
  type        = number
}

variable "app_port" {
  description = "TCP port the application listens on."
  type        = number
  default     = 80
}

variable "enable_alb" {
  description = "Whether to provision a public-facing Application Load Balancer."
  type        = bool
  default     = false
}

variable "alb_allowed_cidrs" {
  description = "CIDR blocks allowed to reach the public ALB on HTTP/HTTPS."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "acm_certificate_arn" {
  description = "Optional ACM certificate ARN to enable HTTPS (443) listener on the ALB."
  type        = string
  default     = ""
}

variable "db_engine_version" {
  description = "PostgreSQL engine version."
  type        = string
}

variable "db_instance_class" {
  description = "RDS instance class."
  type        = string
  default     = "db.t4g.micro"
}

variable "db_allocated_storage" {
  description = "Allocated storage in GiB for RDS."
  type        = number
  default     = 20
}

variable "db_name" {
  description = "Initial database name."
  type        = string
}

variable "db_username" {
  description = "Master username for RDS PostgreSQL."
  type        = string
  default     = "appadmin"
}

variable "db_multi_az" {
  description = "Whether to enable Multi-AZ deployment for RDS."
  type        = bool
  default     = false
}

variable "db_deletion_protection" {
  description = "Whether to enable deletion protection on the RDS instance."
  type        = bool
  default     = false
}

variable "db_skip_final_snapshot" {
  description = "Whether to skip final snapshot when destroying RDS."
  type        = bool
  default     = true
}

variable "allow_db_from_shared_services" {
  description = "Allow PostgreSQL (5432) access from Shared Services VPC (e.g., VPN/Bastion)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Additional tags applied to workload resources."
  type        = map(string)
  default     = {}
}
