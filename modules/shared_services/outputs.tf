output "vpn_instance_id" {
  description = "Instance ID of the Shared Services VPN / Bastion EC2."
  value       = aws_instance.vpn.id
}

output "vpn_public_ip" {
  description = "Elastic Public IP of the VPN / Bastion EC2."
  value       = aws_eip.vpn.public_ip
}

output "vpn_private_ip" {
  description = "Private IP of the VPN / Bastion EC2."
  value       = aws_instance.vpn.private_ip
}

output "prometheus_instance_id" {
  description = "Instance ID of the Prometheus Monitoring EC2."
  value       = aws_instance.prometheus.id
}

output "prometheus_private_ip" {
  description = "Private IP of the Prometheus Monitoring EC2."
  value       = aws_instance.prometheus.private_ip
}

output "dns_instance_id" {
  description = "Instance ID of the Central DNS EC2."
  value       = aws_instance.dns.id
}

output "dns_private_ip" {
  description = "Private IP of the Central DNS EC2."
  value       = aws_instance.dns.private_ip
}
