output "instance_ids" {
  description = "IDs of the workload EC2 instances."
  value       = aws_instance.app[*].id
}

output "instance_private_ips" {
  description = "Private IPs of the workload EC2 instances."
  value       = aws_instance.app[*].private_ip
}

output "alb_dns_name" {
  description = "DNS name of the public-facing ALB, if enabled."
  value       = var.enable_alb ? aws_lb.this[0].dns_name : null
}

output "alb_arn" {
  description = "ARN of the public-facing ALB, if enabled."
  value       = var.enable_alb ? aws_lb.this[0].arn : null
}

output "db_endpoint" {
  description = "RDS PostgreSQL endpoint."
  value       = aws_db_instance.this.endpoint
}

output "db_secret_arn" {
  description = "AWS Secrets Manager ARN holding the RDS master password."
  value       = try(aws_db_instance.this.master_user_secret[0].secret_arn, null)
}
