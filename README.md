# AWS Shared Services Hub-and-Spoke Architecture (Terraform)

A modular Terraform implementation of a **Shared Services Hub-and-Spoke AWS architecture** in **`ap-south-1` (Asia Pacific - Mumbai)**. It isolates **Development** and **Production** workloads into separate VPCs peered exclusively to a central **Shared Services VPC** housing VPN/Bastion access, Prometheus monitoring, and Central DNS.

---

## Table of Contents

- [Architecture Diagram](#architecture-diagram)
- [Architecture Breakdown](#architecture-breakdown)
- [Verified AWS Console Deployment](#verified-aws-console-deployment)
- [Security & Cost-Optimization Highlights](#security--cost-optimization-highlights)
- [Repository Structure](#repository-structure)
- [Deployment Guide](#deployment-guide)
- [Inputs & Outputs Reference](#inputs--outputs-reference)

---

## Architecture Diagram

```mermaid
flowchart TB
    DevOps["DevOps Team (WireGuard VPN / SSM)"] -->|"UDP 51820"| VPN
    Users["Public Internet Users"] -->|"HTTP 80 / HTTPS 443"| ALB

    subgraph AWS["AWS Cloud · ap-south-1 (Mumbai)"]
        subgraph Shared["Shared Services VPC (10.0.0.0/16)"]
            VPN["VPN / Bastion EC2 (t3.micro, Public + EIP)"]
            PROM["Prometheus Monitoring EC2 (t3.micro, Private)"]
            DNS["Central DNS EC2 (t3.micro, Private)"]
        end

        PeerDev["VPC Peering (Shared <-> Dev)"]
        PeerProd["VPC Peering (Shared <-> Prod)"]

        Shared --- PeerDev --- Dev
        Shared --- PeerProd --- Prod

        subgraph Dev["Development VPC (10.1.0.0/16)"]
            DevApp["Dev EC2 (1x t3.micro, Private App Subnet)"]
            DevDB[("Dev RDS PostgreSQL (Single-AZ, Private DB Subnet)")]
            DevApp -->|"TCP 5432"| DevDB
        end

        subgraph Prod["Production VPC (10.2.0.0/16)"]
            ALB["Public-Facing ALB (Public Subnets · AZ a & b)"]
            ProdApp["Prod EC2s (2x t3.micro, Private App Subnets · AZ a & b)"]
            ProdDB[("Prod RDS PostgreSQL (Multi-AZ, Private DB Subnets)")]
            ALB -->|"TCP 80"| ProdApp
            ProdApp -->|"TCP 5432"| ProdDB
        end
    end
```

---

## Architecture Breakdown

### 1. VPC & Subnet Topology

| VPC | Name | CIDR | Availability Zones | Subnets | Internet & Endpoints |
| --- | --- | --- | --- | --- | --- |
| **Shared Services** | `shared-services-vpc` | `10.0.0.0/16` | `ap-south-1a`, `ap-south-1b` | 1 Public (`10.0.1.0/24`), 2 Private App (`10.0.10.0/24`, `10.0.11.0/24`) | IGW, S3 Gateway Endpoint, SSM Interface Endpoints |
| **Development** | `dev-vpc` | `10.1.0.0/16` | `ap-south-1a`, `ap-south-1b` | 2 Private App (`10.1.10.0/24`, `10.1.11.0/24`), 2 Private DB (`10.1.20.0/24`, `10.1.21.0/24`) | No IGW, S3 Gateway Endpoint, SSM Interface Endpoints |
| **Production** | `prod-vpc` | `10.2.0.0/16` | `ap-south-1a`, `ap-south-1b` | 2 Public (`10.2.1.0/24`, `10.2.2.0/24`), 2 Private App (`10.2.10.0/24`, `10.2.11.0/24`), 2 Private DB (`10.2.20.0/24`, `10.2.21.0/24`) | IGW (for ALB), S3 Gateway Endpoint, SSM Interface Endpoints |

> **Hub-and-Spoke Isolation:** `shared-services-vpc` peers independently with `dev-vpc` and `prod-vpc` (with `allow_remote_vpc_dns_resolution = true`). Because AWS VPC peering is non-transitive, `dev-vpc` and `prod-vpc` have no direct network path to each other.

### 2. Compute, Load Balancing & Database Tiers

| Environment | Resource | Sizing / Config | Placement & Access |
| --- | --- | --- | --- |
| **Shared Services** | `shared-vpn-bastion` | `t3.micro` (AL2023) | Public subnet (`ap-south-1a`) + Elastic IP, `source_dest_check = false`, WireGuard (`51820/udp`) |
| **Shared Services** | `shared-prometheus` | `t3.micro` (AL2023) | Private app subnet (`ap-south-1a`), Prometheus UI (`9090/tcp`) from Shared VPC, scrapes `9100/tcp` across all VPCs |
| **Shared Services** | `shared-central-dns` | `t3.micro` (AL2023) | Private app subnet (`ap-south-1b`), `dnsmasq` `.internal` zone (`53/udp`, `53/tcp` from all 3 VPCs) |
| **Development** | `dev-app-1` | `t3.micro` (AL2023) | Private app subnet (`ap-south-1a`), accessible from Shared Services VPC |
| **Development** | `dev-postgres` | `db.t4g.micro` PostgreSQL | Private DB subnet group (`ap-south-1a`/`1b`), Single-AZ, `gp3` encrypted, Secrets Manager password |
| **Production** | `prod-public-alb` | Internet-facing ALB | Public subnets (`ap-south-1a` & `ap-south-1b`), HTTP `80/tcp` (optional HTTPS `443/tcp` with ACM) |
| **Production** | `prod-app-1`, `prod-app-2` | `2 × t3.micro` (AL2023) | Private app subnets (`ap-south-1a` & `ap-south-1b`), HTTP `80/tcp` allowed only from ALB & Shared VPC |
| **Production** | `prod-postgres` | `db.t4g.micro` PostgreSQL | Private DB subnet group (`ap-south-1a`/`1b`), Multi-AZ, `gp3` encrypted, Secrets Manager password |

---

## Verified AWS Console Deployment

The screenshots below document the provisioned resources in **`ap-south-1` (Mumbai)**.

### 1. VPC Overview

All three Terraform-managed VPCs are active and `Available` with non-overlapping `/16` CIDR blocks (`10.0.0.0/16` for `shared-services-vpc`, `10.1.0.0/16` for `dev-vpc`, and `10.2.0.0/16` for `prod-vpc`):

| VPC Name | VPC ID | CIDR Block | State |
| --- | --- | --- | --- |
| `shared-services-vpc` | `vpc-026ed009f0fbe49fc` | `10.0.0.0/16` | Available |
| `dev-vpc` | `vpc-08050673e60aee57d` | `10.1.0.0/16` | Available |
| `prod-vpc` | `vpc-0e64e33d95dd658cb` | `10.2.0.0/16` | Available |

![AWS VPCs Overview](docs/screenshots/vpcs-overview.png)

---

### 2. Subnet Allocation Across Availability Zones

The VPC module provisions **13 subnets** across `ap-south-1a` and `ap-south-1b` (shown alongside the 3 default VPC subnets in the `Subnets (16)` console view):

- **Shared Services (`3` subnets):** `shared-services-public-ap-south-1a` (`10.0.1.0/24`), `shared-services-private-app-ap-south-1a` (`10.0.10.0/24`), `shared-services-private-app-ap-south-1b` (`10.0.11.0/24`)
- **Development (`4` subnets):** `dev-private-app-ap-south-1a` (`10.1.10.0/24`), `dev-private-app-ap-south-1b` (`10.1.11.0/24`), `dev-private-db-ap-south-1a` (`10.1.20.0/24`), `dev-private-db-ap-south-1b` (`10.1.21.0/24`)
- **Production (`6` subnets):** `prod-public-ap-south-1a` (`10.2.1.0/24`), `prod-public-ap-south-1b` (`10.2.2.0/24`), `prod-private-app-ap-south-1a` (`10.2.10.0/24`), `prod-private-app-ap-south-1b` (`10.2.11.0/24`), `prod-private-db-ap-south-1a` (`10.2.20.0/24`), `prod-private-db-ap-south-1b` (`10.2.21.0/24`)

![AWS Subnets Overview](docs/screenshots/subnets-overview.png)

---

### 3. Shared Services VPC Resource Map

The `shared-services-vpc` (`vpc-026ed009f0fbe49fc`) Resource Map shows the 3 subnets routed across `shared-services-public-rt` (attached to `shared-services-igw` and `shared-services-s3-endpoint`) and `shared-services-private-app-rt` (attached to `shared-services-s3-endpoint`):

![Shared Services VPC Resource Map](docs/screenshots/shared-services-vpc-resource-map.png)

---

### 4. Production VPC Resource Map

The `prod-vpc` (`vpc-0e64e33d95dd658cb`) Resource Map shows all 6 subnets across `ap-south-1a` and `ap-south-1b` mapped to their tier-specific route tables (`prod-public-rt`, `prod-private-app-rt`, `prod-private-db-rt`) and network connections (`prod-igw` and `prod-s3-endpoint`):

![Production VPC Resource Map](docs/screenshots/prod-vpc-resource-map.png)

---

### 5. Running EC2 Instances

The EC2 Instances view (`Instance state = running`) shows `shared-prometheus` (`i-00b3c87b27f2d5a34`, `t3.micro`, `ap-south-1a`) and `dev-app-1` (`i-03865c582a857e29f`, `t3.micro`, `ap-south-1a`) running in private subnets with **no public IPv4 addresses** and `3/3 checks passed` (alongside a pre-existing `t3.small` instance `i-0d87829f1fe7cda00` in the account):

![Running EC2 Instances](docs/screenshots/ec2-instances.png)

---

## Security & Cost-Optimization Highlights

- **No NAT Gateways:** Avoids per-VPC NAT Gateway hourly charges. Outbound S3 traffic uses free **S3 Gateway Endpoints**, and private EC2 administration uses **AWS Systems Manager (SSM) Session Manager** via toggleable Interface VPC Endpoints (`ssm`, `ssmmessages`, `ec2messages`).
- **Keyless EC2 Access:** Every EC2 instance uses an `AmazonSSMManagedInstanceCore` IAM instance profile—no SSH key pairs or inbound port `22` rules are required.
- **Hardened Instances:** IMDSv2 is enforced (`http_tokens = "required"`) and all EBS `gp3` root volumes are encrypted at rest.
- **Database Protection:** Both Dev and Prod RDS PostgreSQL instances have `publicly_accessible = false`, encrypted `gp3` storage, security groups restricted to their VPC's application tier (and Shared VPC admin access), and master credentials managed automatically by **AWS Secrets Manager** (`manage_master_user_password = true`).
- **ALB Hardening:** The Production ALB drops invalid HTTP headers (`drop_invalid_header_fields = true`), and Production EC2s reject direct internet traffic.

---

## Repository Structure

```text
.
├── README.md
├── download.svg                        # Original architecture diagram source
├── docs/
│   └── screenshots/                    # AWS Console verification screenshots
│       ├── ec2-instances.png
│       ├── prod-vpc-resource-map.png
│       ├── shared-services-vpc-resource-map.png
│       ├── subnets-overview.png
│       └── vpcs-overview.png
├── versions.tf                         # Terraform >= 1.6.0 & AWS provider ~> 5.80
├── providers.tf                        # AWS provider & default tags
├── variables.tf                        # Root input variables
├── main.tf                             # VPCs, hub-and-spoke peering, workloads, shared services
├── outputs.tf                          # Root outputs (VPC IDs, IPs, ALB DNS, RDS endpoints)
├── terraform.tfvars.example            # Example variable overrides
└── modules/
    ├── vpc/                            # Reusable VPC, subnets, route tables, S3 & SSM endpoints
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── shared_services/                # VPN/Bastion, Prometheus, Central DNS EC2s & SGs
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    └── workload/                       # Reusable Dev/Prod compute, optional ALB, and RDS Postgres
        ├── main.tf
        ├── variables.tf
        └── outputs.tf
```

---

## Deployment Guide

### Prerequisites

- **Terraform** `>= 1.6.0`
- **AWS CLI** authenticated to your target AWS account (`aws sts get-caller-identity`)

### Deploy

```bash
# 1. Configure variables (restrict vpn_allowed_cidrs to your DevOps IP before applying)
cp terraform.tfvars.example terraform.tfvars

# 2. Initialize, validate, and review the execution plan
terraform init
terraform validate
terraform plan -out=tfplan

# 3. Apply the plan
terraform apply tfplan
```

### Connecting to Instances via SSM Session Manager

Because private instances have no public IPs and no SSH keys, connect using AWS SSM:

```bash
aws ssm start-session --target <instance-id> --region ap-south-1
```

To retrieve the WireGuard server public key on `shared-vpn-bastion` and add DevOps client peers, connect via SSM and inspect `/etc/wireguard/server.pub` and `/etc/wireguard/wg0.conf`.

### Clean Up

```bash
terraform destroy
```

---

## Inputs & Outputs Reference

### Key Root Variables (`variables.tf`)

| Variable | Default | Description |
| --- | --- | --- |
| `aws_region` | `"ap-south-1"` | Target AWS region |
| `shared_vpc_cidr` | `"10.0.0.0/16"` | Shared Services VPC CIDR |
| `dev_vpc_cidr` | `"10.1.0.0/16"` | Development VPC CIDR |
| `prod_vpc_cidr` | `"10.2.0.0/16"` | Production VPC CIDR |
| `ec2_instance_type` | `"t3.micro"` | EC2 instance type across all environments |
| `enable_ssm_endpoints` | `true` | Create SSM Interface VPC endpoints in each VPC |
| `vpn_allowed_cidrs` | `["0.0.0.0/0"]` | Allowed source CIDRs for WireGuard (`51820/udp`) |
| `alb_allowed_cidrs` | `["0.0.0.0/0"]` | Allowed source CIDRs for the Prod public ALB |
| `prod_acm_certificate_arn` | `""` | Optional ACM certificate ARN to enable HTTPS (`443`) on the Prod ALB |
| `db_instance_class` | `"db.t4g.micro"` | RDS PostgreSQL instance class |
| `prod_db_multi_az` | `true` | Enable Multi-AZ for Production RDS |

### Root Outputs (`outputs.tf`)

| Output | Description |
| --- | --- |
| `shared_services_vpc_id` | Shared Services VPC ID |
| `shared_services_instances` | Instance IDs and IPs for `vpn`, `prometheus`, and `dns` |
| `vpc_peering_ids` | `shared_to_dev` and `shared_to_prod` peering connection IDs |
| `dev_environment` | Dev VPC ID, EC2 instance ID/IP, RDS endpoint, and Secrets Manager ARN |
| `prod_environment` | Prod VPC ID, public ALB DNS name, EC2 instance IDs/IPs, RDS endpoint, and Secrets Manager ARN |
