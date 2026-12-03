# AWS EKS GitOps 3-Tier Platform

A production-style, cloud-native **3-tier Node.js application** (`web` ↔ `api` ↔ `postgres`) on **AWS EKS**, provisioned with **Terraform** and delivered via **ArgoCD App-of-Apps (`ApplicationSet`s)**, **Helm**, **AWS Secrets Manager + External Secrets Operator**, **Prometheus Operator**, **Fluent Bit → CloudWatch**, and **Amazon CloudFront**.

---

## Key Highlights

- **Infrastructure as Code (Terraform)**: Modular AWS architecture (`VPC`, `EKS`, `RDS PostgreSQL 16`, `ECR`, `CloudFront`, `Secrets Manager`, `IRSA`, `CloudWatch`) using native S3 remote state locking (`use_lockfile = true`, no DynamoDB required).
- **Pure GitOps on EKS**: Terraform installs **only ArgoCD** plus a `root-apps` bootstrap `Application`. All cluster add-ons and workloads are declaratively managed by two ArgoCD `ApplicationSet`s:
  - **`cluster-addons`** ([cluster-addons.yaml](infra/argocd/cluster-addons.yaml)): `aws-load-balancer-controller`, `metrics-server`, `aws-for-fluent-bit`, `kube-prometheus-stack`, and `external-secrets`.
  - **`cluster-application`** ([cluster-application.yaml](infra/argocd/cluster-application.yaml)): `node-3tier-prod` Helm release ([infra/helm/node-3tier](infra/helm/node-3tier)).
- **Security & Secret Management**:
  - Private RDS PostgreSQL 16 in isolated DB subnets (`publicly_accessible = false`, encrypted storage, TLS enforced via `DB_SSL=true`, SG restricted to EKS security groups).
  - Zero plaintext DB secrets in Git: credentials live in **AWS Secrets Manager** and sync into Kubernetes via **External Secrets Operator** (`SecretStore` + `ExternalSecret` + IRSA).
  - Non-root containers (`runAsNonRoot: true`, `runAsUser: 100`, `allowPrivilegeEscalation: false`) and IRSA for all AWS-facing controllers.
- **High Availability & Zero-Downtime Rollouts**: Multi-AZ EKS nodes, `topologySpreadConstraints` across AZs, `HorizontalPodAutoscaler` (`2–10` replicas), `PodDisruptionBudget` (`minAvailable: 1`), `RollingUpdate` (`maxUnavailable: 0`), `/healthz` + `/readyz` probes, and RDS automated daily backups with Point-in-Time Recovery (PITR).
- **Observability**: Both `web` and `api` emit structured JSON logs (shipped off-host by Fluent Bit to CloudWatch Logs) and expose `prom-client` `/metrics` (counters, HTTP duration histograms, and Node.js runtime metrics) scraped by Prometheus `ServiceMonitor` + `PrometheusRule` alerts.
- **Automated CI Validation**: GitHub Actions ([.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml)) runs linting, `node:test` unit tests, `bash -n`, `terraform fmt -check`, `terraform validate`, `helm lint`, `helm template`, and `docker build` checks on every push/PR with zero stored AWS credentials.

---

## Repository Structure

```text
.
├── api/                              # Express API tier (/healthz, /readyz, prom-client /metrics, DB_SSL, tests, Dockerfile)
├── web/                              # Express/Jade Web tier (/healthz, /readyz, prom-client /metrics, tests, Dockerfile)
├── infra/
│   ├── terraform/
│   │   ├── modules/node-3tier/       # Reusable AWS module (VPC, EKS, RDS, ECR, CloudFront, Secrets Manager, IRSA, ArgoCD)
│   │   └── environments/prod/        # Production environment configuration (S3 native locking backend)
│   ├── helm/node-3tier/              # App Helm chart (Deployments, HPA, PDB, Ingress, ExternalSecret, ServiceMonitor)
│   └── argocd/                       # GitOps ApplicationSets (cluster-addons.yaml, cluster-application.yaml)
├── scripts/
│   └── validate.sh                   # Full local lint, unit test, Terraform & Helm validation suite
├── .github/workflows/ci-cd.yml       # GitHub Actions CI pipeline (test, lint, IaC validate, Docker build check)
├── docs/architecture.md              # System & CI/CD Mermaid diagrams + requirement mapping
└── docker-compose.yml                # Local development stack (Postgres, Redis, API, Web)
```

---

## Quick Start (Local Development & Validation)

1. **Run the full validation suite**:
   ```sh
   ./scripts/validate.sh
   ```
   *(Runs `npm run lint` + `npm test` for `api` & `web`, `bash -n`, `terraform fmt -check`, `terraform validate`, `helm lint`, and `helm template`.)*

2. **Start the local 3-tier stack**:
   ```sh
   docker compose up -d --build
   ```
   - Web: `http://localhost:3000` (`/healthz`, `/readyz`, `/metrics`)
   - API: `http://localhost:3001` (`/healthz`, `/readyz`, `/metrics`, `/api/status`)

---

## Production Deployment (AWS + GitOps)

1. **Configure remote state & variables**:
   - Set your S3 state bucket in [infra/terraform/environments/prod/backend.tf](infra/terraform/environments/prod/backend.tf).
   - Provide the RDS master password via environment variable: `export TF_VAR_db_password="..."`.
   - Replace placeholder values (`<AWS_ACCOUNT_ID>`, `<VPC_ID>`, `<RDS_ENDPOINT>`, `<ECR_REGISTRY>`) in [infra/argocd/cluster-addons.yaml](infra/argocd/cluster-addons.yaml) and [infra/argocd/cluster-application.yaml](infra/argocd/cluster-application.yaml) with your provisioned outputs.
2. **Provision AWS infrastructure & ArgoCD**:
   ```sh
   terraform -chdir=infra/terraform/environments/prod init
   terraform -chdir=infra/terraform/environments/prod apply
   ```
3. **Sync & Verify**:
   ArgoCD's `root-apps` reconciles `cluster-addons` and `cluster-application`:
   ```sh
   kubectl get applicationsets,applications -n argocd
   kubectl get ingress -A
   kubectl get pods -n prod
   ```

---

## Architecture & Design

See [docs/architecture.md](docs/architecture.md) for the full system diagram, CI/CD flow, security boundaries, and failure-handling details.

---

## Security, High Availability & Production Enhancements

The default configuration is tuned for **low cost / AWS Free Tier compatibility** (`t3.small` nodes, single-AZ `db.t3.micro`, 1 NAT Gateway, CloudFront `PriceClass_100`). For a full enterprise production environment, the following enhancements are recommended:

| Area | Current State (Cost-Optimized) | Recommended Enterprise Enhancement |
| --- | --- | --- |
| **RDS High Availability & Backups** | Single-AZ `db.t3.micro` (`db_multi_az = false`), 1-day Free Tier retention | Enable **`db_multi_az = true`**, larger instance (`db.t3.medium`+), and **7–35 day** backup retention |
| **NAT Gateway** | 1 NAT Gateway (single-AZ egress SPOF) | Deploy **1 NAT Gateway per AZ** |
| **End-to-End TLS & Edge Security** | CloudFront `PriceClass_100` terminates HTTPS; CloudFront → ALB & ArgoCD UI use HTTP (`port 80`), and ALB is directly reachable | Upgrade to **`PriceClass_All`**, add **Route 53 + ACM TLS** on ALBs, restrict ALB SG to **CloudFront managed prefix list**, attach **AWS WAF**, and restrict ArgoCD UI (VPN/IP allowlist + SSO) |
| **Observability Retention** | 7-day CloudWatch & Prometheus retention | **30–90 day** retention + **Amazon Managed Prometheus / Grafana** for long-term capacity planning |
| **Secrets & TLS Verification** | DB password stored in AWS Secrets Manager + synced via External Secrets Operator; `rejectUnauthorized: false` in `api/app.js` | Verify the **RDS CA cert** (`rejectUnauthorized: true`) and use **IAM OIDC (`role-to-assume`)** if adding ECR push to CI |
| **IAM & Pod Isolation** | Broad AWS managed policies for ALB Controller & Fluent Bit IRSA; no `NetworkPolicy` | Scope IRSA roles to minimal custom IAM policies and add Kubernetes **`NetworkPolicy`** rules across `prod`, `monitoring`, and `argocd` |
| **Node Pod Density** | `t3.small` capped at 11 pods/node (`kubelet --max-pods=11`) | Use **`t3.medium`+** or **Karpenter** (with VPC CNI prefix delegation on new nodes) for higher pod density during rolling updates |
| **Terraform Delivery Pipeline** | CI runs `terraform fmt -check` & `validate` only; `apply` is run manually from CLI | Adopt **Atlantis** (PR-driven `atlantis plan` / `atlantis apply` with locks) or **GitHub Actions (`plan` on PR + OIDC `apply` on `main` with Environment approval)** / **Terraform Cloud** |
