variable "name_prefix" {
  description = "Prefix for shared services resource names."
  type        = string
  default     = "shared"
}

variable "vpc_id" {
  description = "Shared Services VPC ID."
  type        = string
}

variable "shared_vpc_cidr" {
  description = "CIDR block of the Shared Services VPC."
  type        = string
}

variable "dev_vpc_cidr" {
  description = "CIDR block of the peered Development VPC."
  type        = string
}

variable "prod_vpc_cidr" {
  description = "CIDR block of the peered Production VPC."
  type        = string
}

variable "public_subnet_id" {
  description = "Public subnet ID for the VPN / Bastion EC2 instance."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for Prometheus and Central DNS EC2 instances."
  type        = list(string)
}

variable "ami_id" {
  description = "Amazon Linux 2023 AMI ID."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for shared services instances."
  type        = string
  default     = "t3.micro"
}

variable "vpn_allowed_cidrs" {
  description = "CIDR blocks allowed to connect to the WireGuard VPN endpoint (UDP 51820)."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "vpn_tunnel_cidr" {
  description = "Virtual CIDR used by WireGuard VPN clients."
  type        = string
  default     = "10.99.0.0/24"
}

variable "internal_dns_records" {
  description = "Map of internal DNS hostnames (e.g., dev-app-1.dev.internal) to private IP addresses."
  type        = map(string)
  default     = {}
}

variable "tags" {
  description = "Additional tags for shared services resources."
  type        = map(string)
  default     = {}
}
