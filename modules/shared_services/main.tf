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
  name               = "${var.name_prefix}-ec2-ssm-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json

  tags = var.tags
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.ssm.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ssm" {
  name = "${var.name_prefix}-ec2-ssm-profile"
  role = aws_iam_role.ssm.name
}

# --- Security Groups ---

resource "aws_security_group" "vpn" {
  name        = "${var.name_prefix}-vpn-sg"
  description = "Security group for Shared Services VPN / Bastion EC2"
  vpc_id      = var.vpc_id

  ingress {
    description = "WireGuard VPN from DevOps allowed CIDRs"
    from_port   = 51820
    to_port     = 51820
    protocol    = "udp"
    cidr_blocks = var.vpn_allowed_cidrs
  }

  egress {
    description = "Allow outbound for VPN routing and package installation"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-vpn-sg"
  })
}

resource "aws_security_group" "prometheus" {
  name        = "${var.name_prefix}-prometheus-sg"
  description = "Security group for Shared Services Prometheus Monitoring EC2"
  vpc_id      = var.vpc_id

  ingress {
    description = "Prometheus UI/API from Shared Services VPC (VPN/Bastion)"
    from_port   = 9090
    to_port     = 9090
    protocol    = "tcp"
    cidr_blocks = [var.shared_vpc_cidr]
  }

  ingress {
    description = "Node exporter self-scrape"
    from_port   = 9100
    to_port     = 9100
    protocol    = "tcp"
    self        = true
  }

  egress {
    description = "Scrape targets across Shared, Dev, and Prod VPCs"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.shared_vpc_cidr, var.dev_vpc_cidr, var.prod_vpc_cidr]
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-prometheus-sg"
  })
}

resource "aws_security_group" "dns" {
  name        = "${var.name_prefix}-dns-sg"
  description = "Security group for Shared Services Central DNS EC2"
  vpc_id      = var.vpc_id

  ingress {
    description = "DNS UDP from Shared, Dev, and Prod VPCs"
    from_port   = 53
    to_port     = 53
    protocol    = "udp"
    cidr_blocks = [var.shared_vpc_cidr, var.dev_vpc_cidr, var.prod_vpc_cidr]
  }

  ingress {
    description = "DNS TCP from Shared, Dev, and Prod VPCs"
    from_port   = 53
    to_port     = 53
    protocol    = "tcp"
    cidr_blocks = [var.shared_vpc_cidr, var.dev_vpc_cidr, var.prod_vpc_cidr]
  }

  ingress {
    description     = "Node exporter scrape from Prometheus"
    from_port       = 9100
    to_port         = 9100
    protocol        = "tcp"
    security_groups = [aws_security_group.prometheus.id]
  }

  egress {
    description = "Allow internal VPC and AWS DNS/SSM endpoint access"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [var.shared_vpc_cidr, var.dev_vpc_cidr, var.prod_vpc_cidr]
  }

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-dns-sg"
  })
}

# --- EC2 Instance 1: VPN / Bastion ---

resource "aws_instance" "vpn" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  subnet_id                   = var.public_subnet_id
  vpc_security_group_ids      = [aws_security_group.vpn.id]
  iam_instance_profile        = aws_iam_instance_profile.ssm.name
  associate_public_ip_address = false
  source_dest_check           = false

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

# Enable IPv4 forwarding for VPN routing to peered VPCs
cat <<'EOF' > /etc/sysctl.d/99-vpn-forward.conf
net.ipv4.ip_forward = 1
EOF
sysctl --system

dnf install -y wireguard-tools iptables-nft || true

mkdir -p /etc/wireguard
chmod 700 /etc/wireguard
if [ ! -f /etc/wireguard/server.key ]; then
  wg genkey | tee /etc/wireguard/server.key | wg pubkey > /etc/wireguard/server.pub
  chmod 600 /etc/wireguard/server.key
fi

PRIMARY_IF=$(ip route show default | awk '/default/ {print $5; exit}')
SERVER_PRIV=$(cat /etc/wireguard/server.key)

cat <<EOF > /etc/wireguard/wg0.conf
[Interface]
Address = ${cidrhost(var.vpn_tunnel_cidr, 1)}/24
ListenPort = 51820
PrivateKey = $SERVER_PRIV
PostUp = iptables -A FORWARD -i wg0 -j ACCEPT; iptables -t nat -A POSTROUTING -o $PRIMARY_IF -j MASQUERADE
PostDown = iptables -D FORWARD -i wg0 -j ACCEPT; iptables -t nat -D POSTROUTING -o $PRIMARY_IF -j MASQUERADE
# Add [Peer] blocks for DevOps engineers (AllowedIPs: ${var.shared_vpc_cidr}, ${var.dev_vpc_cidr}, ${var.prod_vpc_cidr})
EOF
chmod 600 /etc/wireguard/wg0.conf

systemctl enable --now wg-quick@wg0 || true
  EOT

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-vpn-bastion"
    Role = "vpn"
  })
}

resource "aws_eip" "vpn" {
  domain   = "vpc"
  instance = aws_instance.vpn.id

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-vpn-eip"
  })
}

# --- EC2 Instance 2: Prometheus Monitoring ---

resource "aws_instance" "prometheus" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = var.private_subnet_ids[0]
  vpc_security_group_ids = [aws_security_group.prometheus.id]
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
hostnamectl set-hostname ${var.name_prefix}-prometheus

mkdir -p /etc/prometheus /var/lib/prometheus

cat <<'EOF' > /etc/prometheus/prometheus.yml
global:
  scrape_interval: 15s
  evaluation_interval: 15s

scrape_configs:
  - job_name: "prometheus"
    static_configs:
      - targets: ["localhost:9090"]

  - job_name: "shared-services"
    static_configs:
      - targets:
          - "vpn.shared.internal:9100"
          - "dns.shared.internal:9100"

  - job_name: "dev-nodes"
    static_configs:
      - targets:
          - "dev-app-1.dev.internal:9100"

  - job_name: "prod-nodes"
    static_configs:
      - targets:
          - "prod-app-1.prod.internal:9100"
          - "prod-app-2.prod.internal:9100"
EOF
  EOT

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-prometheus"
    Role = "prometheus"
  })
}

# --- EC2 Instance 3: Central DNS Server ---

resource "aws_instance" "dns" {
  ami                    = var.ami_id
  instance_type          = var.instance_type
  subnet_id              = element(var.private_subnet_ids, 1)
  vpc_security_group_ids = [aws_security_group.dns.id]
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
hostnamectl set-hostname ${var.name_prefix}-central-dns

mkdir -p /etc/dnsmasq.d
cat <<EOF > /etc/dnsmasq.d/internal-zones.conf
# Forward unknown queries to Shared Services VPC AWS DNS resolver
server=${cidrhost(var.shared_vpc_cidr, 2)}
domain-needed
bogus-priv
local=/internal/
domain=internal

address=/vpn.shared.internal/${aws_instance.vpn.private_ip}
address=/prometheus.shared.internal/${aws_instance.prometheus.private_ip}
%{for hostname, ip in var.internal_dns_records~}
address=/${hostname}/${ip}
%{endfor~}
EOF
  EOT

  tags = merge(var.tags, {
    Name = "${var.name_prefix}-central-dns"
    Role = "dns"
  })
}
