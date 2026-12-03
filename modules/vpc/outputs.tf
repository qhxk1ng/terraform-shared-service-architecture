output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr" {
  description = "CIDR block of the VPC."
  value       = aws_vpc.this.cidr_block
}

output "public_subnet_ids" {
  description = "List of public subnet IDs."
  value       = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  description = "List of private application subnet IDs."
  value       = aws_subnet.private_app[*].id
}

output "private_db_subnet_ids" {
  description = "List of private database subnet IDs."
  value       = aws_subnet.private_db[*].id
}

output "public_route_table_id" {
  description = "Public route table ID, or null if no public subnets exist."
  value       = local.has_public_subnets ? aws_route_table.public[0].id : null
}

output "private_app_route_table_id" {
  description = "Private application route table ID."
  value       = aws_route_table.private_app.id
}

output "private_db_route_table_id" {
  description = "Private database route table ID, or null if no private DB subnets exist."
  value       = local.has_private_db_subnets ? aws_route_table.private_db[0].id : null
}
