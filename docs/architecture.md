# 3-Tier Node.js Continuous Delivery Architecture

## 1. System Architecture Diagram

```mermaid
flowchart TB
    Users["Internet Clients (Global)"] -->|"HTTPS (TLS)"| CF["Amazon CloudFront CDN<br/>PriceClass_100 Edge Caching"]
    CF -->|"/* (Web) & /api/* (API)"| ALB["Application Load Balancer (Public Subnets)<br/>AWS Load Balancer Controller"]
    Users -->|"HTTP"| ArgoALB["ArgoCD ALB (Public Subnets)<br/>GitOps UI & API"]

    subgraph VPC["AWS VPC (10.0.0.0/16)"]
        subgraph Public["Public Subnets (AZ-a / AZ-b)"]
            ALB
            ArgoALB
            NAT["NAT Gateway"]
        end

        subgraph PrivateApp["Private App Subnets (AZ-a / AZ-b) - Amazon EKS"]
            ArgoCD["ArgoCD (App-of-Apps)<br/>cluster-addons + cluster-application"]
            Addons["Cluster Add-ons (kube-system / monitoring)<br/>ALB Controller, metrics-server, Fluent Bit,<br/>kube-prometheus-stack (Prometheus/Grafana/Alertmanager)"]
            WebPods["Web Tier Pods (Deployment + HPA + PDB)<br/>RollingUpdate maxUnavailable: 0"]
            ApiPods["API Tier Pods (Deployment + HPA + PDB)<br/>RollingUpdate maxUnavailable: 0"]
        end

        subgraph PrivateDB["Private DB Subnets (No Internet Access)"]
            RDS["Amazon RDS PostgreSQL 16<br/>Encrypted + TLS (DB_SSL) + Automated Backups & PITR"]
        end
    end

    ALB --> WebPods
    ALB --> ApiPods
    ArgoALB --> ArgoCD
    ArgoCD -.->|"GitOps Sync"| Addons
    ArgoCD -.->|"GitOps Sync"| WebPods
    ArgoCD -.->|"GitOps Sync"| ApiPods
    WebPods --> ApiPods
    ApiPods -->|"Port 5432 over TLS (DB SG only)"| RDS
    WebPods -.->|"Structured JSON Logs via Fluent Bit"| CW["Amazon CloudWatch Logs & Dashboards<br/>+ Prometheus / Grafana"]
    ApiPods -.->|"Structured JSON Logs & /metrics"| CW
    RDS -.->|"RDS Logs & CloudWatch Alarms"| CW
```

## 2. CI/CD & GitOps Pipeline (GitHub Actions + ArgoCD)

```mermaid
flowchart LR
    Dev["Developer Push / PR"] --> GHA["GitHub Actions"]
    GHA --> Test["1. Lint, Test & Validate<br/>npm run lint & npm test (api & web)<br/>bash -n | terraform fmt & validate<br/>helm lint & helm template"]
    Test --> Build["2. Build & Push (when AWS secrets set)<br/>Docker builds (web & api)<br/>Push to Amazon ECR"]
    Build --> Bump["3. GitOps Commit<br/>Update infra/helm/node-3tier/values.yaml"]
    Bump --> Argo["4. ArgoCD App-of-Apps Sync<br/>root-apps -> cluster-addons & cluster-application<br/>selfHeal + prune | RollingUpdate (maxUnavailable: 0)"]
```

## 3. Architecture & Requirement Mapping

| Requirement | Implementation |
| --- | --- |
| **Web & API exposed; DB isolated** | CloudFront + ALB expose `/` (Web) and `/api/*` (API). RDS PostgreSQL 16 sits in `private_db` subnets with `publicly_accessible = false` and a Security Group allowing port `5432` **only** from EKS security groups over TLS (`DB_SSL=true`). |
| **Provisioned via IaC + GitOps** | Terraform (`infra/terraform/`) provisions VPC, EKS, RDS, ECR, CloudFront, IRSA roles, and **only ArgoCD** (+ `root-apps` bootstrap). All EKS add-ons (`cluster-addons` `ApplicationSet`) and the 3-tier app (`cluster-application` `ApplicationSet`) are managed by ArgoCD from YAML in `infra/argocd/`. |
| **Handle instance/node failures** | Multi-AZ EKS Node Group (`t3.small`, `min_size = 2`), `topologySpreadConstraints` spreading pods across AZs, `PodDisruptionBudget` (`minAvailable: 1`), and HorizontalPodAutoscaler (`2–10` replicas). |
| **Zero-downtime updates** | Kubernetes `RollingUpdate` with `maxUnavailable: 0, maxSurge: 1`, HTTP `/healthz` & `/readyz` probes, and ArgoCD automated sync (`selfHeal` + `prune`). |
| **Automated CI/CD + tests** | `.github/workflows/ci-cd.yml` runs `npm run lint` + `npm test`, `bash -n`, `terraform fmt -check`, `terraform validate`, `helm lint`, and `helm template`; pushes images to ECR and bumps image tags in `values.yaml` when AWS secrets are configured. |
| **Daily DB backups** | RDS automated daily backups (`backup_retention_period = 1` on Free Tier; up to 35 days) with continuous WAL archiving and Point-in-Time Recovery (PITR) in AWS-managed S3. |
| **Off-host centralized logs** | Web & API emit structured JSON logs to stdout; `aws-for-fluent-bit` (IRSA-enabled) ships logs off-host to CloudWatch Log Groups (`/eks/node-3tier-prod/web`). |
| **Historical metrics & alerting** | Web & API expose `/metrics` (Prometheus format) scraped by `kube-prometheus-stack` (Prometheus, Grafana, Alertmanager) via `ServiceMonitor` & `PrometheusRule`, alongside CloudWatch Dashboards & RDS CPU Alarms. |
| **CDN** | Amazon CloudFront (`PriceClass_100`) routes global HTTPS traffic to the Web/API ALB origin. |

## 4. Possible Enhancements (Cost-Optimized vs. Full Enterprise)

The current `prod` deployment is tuned for low cost / AWS Free Tier (`t3.small` nodes, single-AZ `db.t3.micro`, single NAT Gateway, CloudFront `PriceClass_100`). For a higher-budget enterprise environment, the following enhancements can be enabled:

| Enhancement | Current (Cost-Optimized) | Enterprise / Costly Option | Impact |
| --- | --- | --- | --- |
| **NAT Gateways** | 1 NAT Gateway (`~$32/mo`) | 1 NAT Gateway **per AZ** (`~$65+/mo`) | Eliminates cross-AZ NAT single point of failure |
| **RDS High Availability & Backups** | Single-AZ `db.t3.micro` (`db_multi_az = false`, 1-day Free Tier retention) | **Multi-AZ RDS** (`db_multi_az = true`), `db.t3.medium`+, 7–35 day retention | Automatic ~60s standby failover, higher IOPS, longer PITR |
| **EKS Compute & Autoscaling** | `3 × t3.small` Managed Node Group | `t3.medium` / `m6i.large` nodes + **Karpenter** node autoscaler | Higher pod density & faster workload bin-packing |
| **CDN & Edge Security** | CloudFront `PriceClass_100` (default cert) | `PriceClass_All` + **AWS WAF** + **Route 53 + ACM custom TLS** | Global edge PoPs, DDoS/OWASP protection, custom domain |
| **Observability Retention** | 7-day CloudWatch & Prometheus retention | 30–90 day retention + **Amazon Managed Prometheus / Grafana** | Long-term historical capacity planning |
| **Terraform Pipeline** | CI checks `fmt` & `validate`; manual CLI `apply` | **Atlantis** (PR `plan`/`apply` + state locks) or **GitHub Actions OIDC + Environment approval** | Automated, auditable IaC reviews & drift prevention |
