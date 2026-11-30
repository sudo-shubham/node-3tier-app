# 3-Tier Node.js Continuous Delivery Architecture

## 1. System Architecture Diagram

```mermaid
flowchart TB
    Users["Internet Clients (Global)"] --> CF["Amazon CloudFront CDN<br/>Geo-distributed Edge Caching"]
    CF -->|"/* (Web) & /api/* (API)"| ALB["Application Load Balancer (Public Subnets)<br/>Multi-AZ"]

    subgraph VPC["AWS VPC (10.0.0.0/16)"]
        subgraph Public["Public Subnets (AZ-a / AZ-b)"]
            ALB
            NAT["NAT Gateway"]
        end

        subgraph PrivateApp["Private App Subnets (AZ-a / AZ-b) - Amazon EKS"]
            WebPods["Web Tier Pods (Deployment + HPA + PDB)<br/>RollingUpdate maxUnavailable: 0"]
            ApiPods["API Tier Pods (Deployment + HPA + PDB)<br/>RollingUpdate maxUnavailable: 0"]
            BackupCron["Daily Backup CronJob<br/>(02:00 UTC pg_dump)"]
        end

        subgraph PrivateDB["Private DB Subnets (No Internet Access)"]
            RDS["Amazon RDS PostgreSQL (Multi-AZ)<br/>Encrypted + Automated Daily Snapshots"]
        end
    end

    ALB --> WebPods
    ALB --> ApiPods
    WebPods --> ApiPods
    ApiPods -->|"Port 5432 (DB SG only)"| RDS
    BackupCron -->|"pg_dump | gzip"| S3["Amazon S3 Backup Bucket<br/>Versioned + SSE-S3 + 90d Lifecycle"]
    WebPods -.->|"Structured JSON Logs"| CW["Amazon CloudWatch Logs & Dashboards<br/>+ Prometheus / Grafana"]
    ApiPods -.->|"Structured JSON Logs & /metrics"| CW
    RDS -.->|"RDS Logs & Metrics"| CW
```

## 2. CI/CD & GitOps Pipeline (GitHub Actions + ArgoCD)

```mermaid
flowchart LR
    Dev["Developer Push / PR"] --> GHA["GitHub Actions"]
    GHA --> Test["1. Test & Validate<br/>npm test (api & web)<br/>terraform validate (test & prod)<br/>helm lint"]
    Test --> Build["2. Build & Push<br/>Docker multi-stage builds<br/>Push to Amazon ECR"]
    Build --> Bump["3. GitOps Commit<br/>Update helm/node-3tier/values.yaml<br/>& Mirror to Toptal Git"]
    Bump --> Argo["4. ArgoCD Auto-Sync<br/>Watches Git repo (selfHeal + prune)<br/>RollingUpdate (maxUnavailable: 0)"]
```

## 3. Requirement Mapping (Interview Talking Points)

| Requirement | Implementation |
| --- | --- |
| **Web & API exposed; DB isolated** | CloudFront + ALB expose `/` (Web) and `/api/*` (API). RDS sits in `private_db` subnets with `publicly_accessible = false` and Security Group allowing port `5432` **only** from EKS nodes. |
| **Provisioned via IaC** | Complete Terraform configuration in `terraform/` supporting both **Floci** (`http://localhost:4566`) for local AWS emulation and live **AWS** (`prod.tfvars`). |
| **Handle instance/node failures** | Multi-AZ EKS Node Group (`min_size = 2`), `podAntiAffinity` spreading pods across nodes/AZs, `PodDisruptionBudget` (`minAvailable: 1`), and RDS Multi-AZ failover. |
| **Zero-downtime updates** | Kubernetes `RollingUpdate` with `maxUnavailable: 0, maxSurge: 1`, HTTP `/healthz` & `/readyz` probes, and `helm upgrade --atomic --wait`. |
| **Automated CI/CD + tests** | `.github/workflows/ci-cd.yml` runs `npm test` (unit/integration tests), `terraform validate`, `helm lint`, builds Docker images, pushes to ECR, and deploys via Helm. |
| **Daily DB & storage backups** | RDS automated daily backups (7-day retention) + Kubernetes `CronJob` (`0 2 * * *`) & `scripts/backup/backup-db.sh` uploading compressed `pg_dump` archives to versioned/encrypted S3. |
| **Off-host centralized logs** | Web & API emit structured JSON logs to stdout, collected off-host into CloudWatch Log Groups (`/eks/node-3tier-*/web`, `/api`, `/db-backup`). |
| **Historical metrics** | API exposes `/metrics` (Prometheus format) scraped by Prometheus + Grafana (`docker-compose.yml` / EKS), alongside CloudWatch Dashboards & Alarms. |
| **CDN** | Amazon CloudFront distribution routes global traffic to the ALB origin with path-based caching (`/*` cached, `/api/*` forwarded). |

## 4. Possible Enhancements (Cost-Optimized vs. Full Enterprise)

The current `prod` deployment is tuned for low cost / AWS Free Tier (`t3.small` nodes, single-AZ `db.t3.micro`, single NAT Gateway, CloudFront `PriceClass_100`). For a higher-budget enterprise environment, the following enhancements can be enabled:

| Enhancement | Current (Cost-Optimized) | Enterprise / Costly Option | Impact |
| --- | --- | --- | --- |
| **NAT Gateways** | 1 NAT Gateway (`~$32/mo`) | 1 NAT Gateway **per AZ** (`~$65+/mo`) | Eliminates cross-AZ NAT single point of failure |
| **RDS High Availability** | Single-AZ `db.t3.micro` (`db_multi_az = false`) | **Multi-AZ RDS** (`db_multi_az = true`) + larger instance (`db.t3.medium` / `db.r6g.large`) | Automatic ~60s standby failover & higher IOPS |
| **EKS Compute & Autoscaling** | `2 × t3.small` Managed Node Group | `t3.medium` / `m6i.large` nodes + **Karpenter** node autoscaler | Faster pod bin-packing & larger workload capacity |
| **CDN & Edge Security** | CloudFront `PriceClass_100` (default cert) | `PriceClass_All` + **AWS WAF** + **Route 53 + ACM custom TLS** | Global edge PoPs, DDoS/OWASP protection, custom domain |
| **Observability Retention** | 7-day CloudWatch & Prometheus retention | 30–90 day retention + **Amazon Managed Prometheus / Grafana** | Long-term historical capacity planning |
