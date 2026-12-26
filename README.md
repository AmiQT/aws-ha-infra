# AWS-HA-Infra: Highly-Available Multi-Tier AWS Architecture

**Production-style three-tier AWS infrastructure in Terraform — Multi-AZ VPC, ALB + EC2 Auto Scaling, RDS PostgreSQL with Secrets Manager, CloudWatch alarms, and FinOps guardrails. Ships with operational runbooks.**

![CI](https://github.com/AmiQT/aws-ha-infra/actions/workflows/ci.yml/badge.svg)
![Terraform](https://img.shields.io/badge/Terraform-%E2%89%A5%201.6-7B42BC?logo=terraform&logoColor=white)
![AWS](https://img.shields.io/badge/AWS-VPC%20%7C%20ALB%20%7C%20ASG%20%7C%20RDS-FF9900?logo=amazonaws&logoColor=white)
![Security](https://img.shields.io/badge/CI-tflint%20%7C%20Trivy%20%7C%20AWS%20Emulator-2088FF?logo=githubactions&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green.svg)

<p>
  <a href="#architecture">Architecture</a> ·
  <a href="#what-this-demonstrates">Features</a> ·
  <a href="#repository-layout">Layout</a> ·
  <a href="#local-playground-zero-cost-aws-emulator">Local Playground</a> ·
  <a href="#deploy">Deploy</a> ·
  <a href="#cost--ha-toggles">Toggles</a> ·
  <a href="#failure-testing-try-these-after-deploy">Chaos Tests</a> ·
  <a href="#runbooks">Runbooks</a>
</p>

---

## Architecture

```mermaid
flowchart TD
    U["Users"] -->|"HTTP/HTTPS"| ALB["Application Load Balancer (public subnets)"]

    subgraph VPC["VPC 10.20.0.0/16"]
        subgraph AZa["AZ a"]
            PA["Public 10.20.0.0/24 - NAT GW"]
            AA["App 10.20.10.0/24 - EC2"]
            DA["DB 10.20.20.0/24 - RDS primary"]
        end
        subgraph AZb["AZ b"]
            PB["Public 10.20.1.0/24"]
            AB["App 10.20.11.0/24 - EC2"]
            DB["DB 10.20.21.0/24 - RDS standby (optional)"]
        end
    end

    ALB -->|":8080"| AA
    ALB -->|":8080"| AB
    AA -->|":5432 TLS"| DA
    AB -->|":5432 TLS"| DA
    DA -.->|"sync replication (Multi-AZ)"| DB
    AA -->|"egress"| PA
    AB -->|"egress"| PA
    AA -.->|"GetSecretValue"| SM["Secrets Manager"]
    ALB -.-> CW["CloudWatch alarms"] --> SNS["SNS email"]
```

| Tier | Subnets | Internet route | What lives there |
| :-- | :-- | :-- | :-- |
| **Public** | `10.20.0-2.0/24` | IGW | ALB, NAT Gateway(s) |
| **App** (private) | `10.20.10-12.0/24` | NAT Gateway (egress only) | EC2 Auto Scaling Group |
| **DB** (isolated) | `10.20.20-22.0/24` | **None** | RDS PostgreSQL |

---

## What this demonstrates

| Area | Implementation |
| :-- | :-- |
| **High availability** | Resources spread over 2–3 AZs · ASG across private subnets · optional NAT-per-AZ · optional RDS Multi-AZ standby |
| **Elasticity** | Target-tracking scaling on CPU · ELB health checks replace bad instances · rolling instance refresh (min 50% healthy) |
| **Network security** | Chained security groups (ALB → App → DB by SG reference) · no SSH/port 22 · isolated DB subnets · default SG locked down |
| **Identity & secrets** | Least-privilege instance role (can read *only* its DB secret) · RDS-managed master password in Secrets Manager — never in code or state · IMDSv2 enforced |
| **Data protection** | Encrypted EBS (gp3) & RDS storage · `rds.force_ssl` · 7-day automated backups + PITR · storage autoscaling · optional deletion protection |
| **Observability** | CloudWatch alarms per tier → SNS (incl. EC2 memory & disk) · 8-widget dashboard (incl. RDS read/write latency) · VPC Flow Logs · Terraform-managed app & cloud-init Log Groups · CloudWatch Agent · RDS slow-query logs |
| **Operations** | Shell access via **SSM Session Manager** · [runbooks](runbooks/) linked from every alarm description |
| **FinOps** | AWS Budget (80% actual / 100% forecast) · S3 Gateway Endpoint to cut NAT data charges · cost toggles for NAT & Multi-AZ · `default_tags` for cost allocation |
| **Delivery** | Modular Terraform with input validation guardrails · GitHub Actions: `fmt`, `validate`, `tflint`, enforced Trivy IaC scan, and zero-cost `terraform apply` integration test against official [AWS Emulator](https://github.com/aws/aws-emulator) |

---

## Repository layout

```
aws-ha-infra/
├── main.tf / variables.tf / outputs.tf / providers.tf / versions.tf
├── Makefile                    # fmt, validate, plan/apply & zero-cost AWS Emulator targets
├── terraform.tfvars.example
├── backend.tf.example          # optional S3 + DynamoDB remote state
├── modules/                    # each module pins Terraform >= 1.6 & AWS provider ~> 5.80
│   ├── network/                # VPC, subnets, IGW, NAT, routes, S3 endpoint, flow logs
│   ├── security/               # ALB / App / DB security groups
│   ├── compute/                # IAM role, launch template, ALB, ASG, scaling policy, user-data
│   ├── database/               # RDS PostgreSQL, parameter group, subnet group
│   └── observability/          # SNS, CloudWatch alarms, dashboard, AWS Budget
├── runbooks/                   # incident playbooks referenced by alarms
├── .github/workflows/ci.yml    # fmt, validate, tflint, Trivy scan & AWS Emulator deploy test
├── .tflint.hcl                 # tflint Terraform & AWS ruleset config
├── .trivyignore                # documented security scan exceptions
├── .editorconfig               # consistent editor formatting rules
└── LICENSE                     # MIT License
```

---

## Local Playground (Zero-Cost AWS Emulator)

Test the entire 65-resource Terraform lifecycle locally (**USD 0**, no AWS account required) using the official open-source [AWS Emulator](https://github.com/aws/aws-emulator) on Linux or Windows WSL2 with Docker:

```bash
make emu-up       # builds & starts aws-emulator locally on https://127.0.0.1:9297
make emu-plan     # runs terraform plan against the local emulator
make emu-apply    # provisions all 65 resources (VPC, ALB, ASG, RDS, Log Groups, Alarms, Budget) in-memory
make emu-destroy  # tears down emulated resources
make emu-down     # stops the emulator container and clears temporary playground state
```

> [!NOTE]
> AWS Emulator emulates the AWS control-plane APIs in memory (validated in `us-west-2`), keeping playground state isolated under `~/.cache/tf-aws-ha-emulator` so your real `.terraform` directory and state remain untouched.

---

## Deploy

**Prerequisites:** Terraform ≥ 1.6, AWS CLI v2 with credentials (`aws configure`), and the [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) for shell access.

```bash
cp terraform.tfvars.example terraform.tfvars   # set alert_email, region, toggles
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

Confirm the SNS subscription email, then verify load balancing across AZs:

```bash
make smoke
# {"service": "aws-ha-infra", "instance_id": "i-0abc...", "availability_zone": "ap-southeast-1a", "db_reachable": true, ...}
# {"service": "aws-ha-infra", "instance_id": "i-0def...", "availability_zone": "ap-southeast-1b", "db_reachable": true, ...}
```

App endpoints: `/` (instance + AZ info), `/health` (ALB liveness), `/ready` (checks RDS reachability).

**Tear down:** `terraform destroy` (RDS takes ~5–10 min).

> [!WARNING]
> This is **not** free-tier. NAT Gateway and ALB bill hourly even when idle. Rough ap-southeast-1 cost with defaults (single NAT, single-AZ RDS, 2× t3.micro): **~USD 2–3/day**. Destroy when you're done; the AWS Budget alarm is there as a safety net.

---

## Cost / HA toggles

| Variable | Sandbox (default) | Production |
| :-- | :-- | :-- |
| `single_nat_gateway` | `true` — 1 NAT | `false` — NAT per AZ (survives AZ loss) |
| `db_multi_az` | `false` | `true` — synchronous standby, auto failover |
| `db_deletion_protection` | `false` | `true` |
| `db_skip_final_snapshot` | `true` | `false` |
| `az_count` | `2` | `3` |
| `acm_certificate_arn` | empty (HTTP) | ACM cert → HTTPS + HTTP→HTTPS redirect |

---

## Failure testing (try these after deploy)

| Experiment | How | Expected |
| :-- | :-- | :-- |
| Kill an instance | `aws ec2 terminate-instances --instance-ids <id>` | ALB stops routing to it; ASG launches a replacement; no downtime |
| Break the app | SSM in → `sudo systemctl stop aws-ha` | Target goes unhealthy → alarm → instance replaced ([Runbook 01](runbooks/01-unhealthy-targets.md)) |
| Load test | `hey -z 5m -c 50 <app_url>` | CPU rises → ASG scales out → scales back in |
| DB failover | `aws rds reboot-db-instance --force-failover` (Multi-AZ) | ~1–2 min blip; same endpoint |

---

## Runbooks

| # | Scenario |
| :-- | :-- |
| [01](runbooks/01-unhealthy-targets.md) | Unhealthy targets / instance replace-loop |
| [02](runbooks/02-alb-5xx-errors.md) | ALB 502 / 503 / 504 and app 5xx |
| [03](runbooks/03-high-cpu-scaling.md) | CPU saturated / scaling not keeping up |
| [04](runbooks/04-rds-connectivity-performance.md) | RDS connectivity, slow queries, storage, recovery |

---

## Author & License
**AmiQT (Muhammad Noor Azami)** — Cloud / DevOps Engineer · [noorazami.me](https://www.noorazami.me)

Licensed under the [MIT License](LICENSE).
