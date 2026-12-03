variable "name" {
  description = "Logical name prefix for the VPC and its resources (e.g., shared-services, dev, prod)."
  type        = string
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC."
  type        = string
}

variable "availability_zones" {
  description = "List of availability zones corresponding to subnet CIDR lists."
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets (empty list if VPC has no public subnets)."
  type        = list(string)
  default     = []
}

variable "private_app_subnet_cidrs" {
  description = "CIDR blocks for private application subnets."
  type        = list(string)
}

variable "private_db_subnet_cidrs" {
  description = "CIDR blocks for private database subnets."
  type        = list(string)
  default     = []
}

variable "create_igw" {
  description = "Whether to create an Internet Gateway and default public route."
  type        = bool
  default     = false
}

variable "enable_s3_endpoint" {
  description = "Whether to create a free S3 Gateway VPC endpoint."
  type        = bool
  default     = true
}

variable "enable_ssm_endpoints" {
  description = "Whether to create Interface VPC endpoints (ssm, ssmmessages, ec2messages) for NAT-less SSM access."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Additional tags applied to VPC resources."
  type        = map(string)
  default     = {}
}
