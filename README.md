# Scalable 3-Tier Node.js Application & Continuous Delivery Architecture

This repository implements a production-grade, scalable, and secure 3-tier Node.js application (`web` ↔ `api` ↔ `postgres`) with Terraform IaC (supporting **AWS** and **Floci** local AWS emulation), **EKS**, **ArgoCD** GitOps, **Prometheus Operator** (`kube-prometheus-stack` for Prometheus, Grafana & Alertmanager), daily **S3** backups, centralized logging, and **CloudFront** CDN.

## Repository Structure

```text
.
├── api/                              # Express API tier (+ /healthz, /readyz, /metrics, tests, Dockerfile)
├── web/                              # Express/Jade Web tier (+ /healthz, /readyz, /metrics, tests, Dockerfile)
├── infra/
│   ├── terraform/
│   │   ├── modules/node-3tier/       # Reusable AWS + Floci + ArgoCD + Prometheus Operator module
│   │   └── environments/
│   │       ├── test/                 # Test environment (Floci local AWS emulator)
│   │       └── prod/                 # Prod environment (EKS + RDS + CloudFront + Operators + ArgoCD)
│   ├── helm/node-3tier/              # App Helm chart (Deployments, HPA, PDB, Ingress, CronJob, ServiceMonitor)
│   └── argocd/                       # Standalone ArgoCD Application manifest
├── scripts/
│   ├── runtime/                      # start.sh, stop.sh, scale.sh
│   └── backup/                       # backup-db.sh, restore-db.sh (AWS S3 & Floci compatible)
├── .github/workflows/                # GitHub Actions CI/CD pipeline (GitOps with ArgoCD)
├── docs/architecture.md              # Architecture & CI/CD Mermaid diagrams + design summary
└── docker-compose.yml                # Local full-stack environment (Floci, Postgres, Redis, API, Web, Monitoring)
```

## Quick Start (Local with Floci & Docker Compose)

1. **Run unit tests**:
   ```sh
   (cd api && npm install && npm test)
   (cd web && npm install && npm test)
   ```
2. **Start local stack (Floci + Postgres + Redis + Web + API)**:
   ```sh
   colima start
   ./scripts/runtime/start.sh local
   ```
3. **Validate & Plan Terraform (`test` env against Floci)**:
   ```sh
   terraform -chdir=infra/terraform/environments/test init
   terraform -chdir=infra/terraform/environments/test validate
   terraform -chdir=infra/terraform/environments/test plan
   ```

## Production Deployment (Single `terraform apply`)

Running `terraform apply` in `infra/terraform/environments/prod` provisions **everything**:
- VPC (public, private app, private DB subnets), EKS cluster & node group, RDS PostgreSQL (Multi-AZ), ECR, S3 backups, CloudFront CDN, CloudWatch Logs & Dashboards
- **Prometheus Operator** (`kube-prometheus-stack`: Prometheus, Grafana, Alertmanager)
- **ArgoCD** + `Application` syncing `infra/helm/node-3tier` (Deployments, HPA, PDB, Ingress, Daily Backup CronJob, `ServiceMonitor`, `PrometheusRule`)

```sh
terraform -chdir=infra/terraform/environments/prod init
terraform -chdir=infra/terraform/environments/prod apply
```

## Architecture & Design

See [docs/architecture.md](docs/architecture.md) for the full system diagram, CI/CD flow, security boundaries, and failure-handling details.
