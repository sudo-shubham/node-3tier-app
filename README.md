# Scalable 3-Tier Node.js Application & Continuous Delivery Architecture

Production-grade, scalable, and secure 3-tier Node.js application (`web` ↔ `api` ↔ `postgres`) deployed on AWS (`ap-southeast-2`) using **Terraform**, **EKS**, **ArgoCD** (App-of-Apps with `ApplicationSet`s), **Helm**, **Prometheus Operator** (`kube-prometheus-stack`), **CloudWatch Logs**, **RDS Automated Backups**, and **CloudFront CDN**.

## Live Endpoints

| Service | URL | Notes |
| --- | --- | --- |
| **Web (CloudFront HTTPS)** | [https://d1zo6j7gtndm50.cloudfront.net/](https://d1zo6j7gtndm50.cloudfront.net/) | Edge-cached HTTPS endpoint (`/healthz`, `/readyz`, `/metrics`) |
| **API (CloudFront HTTPS)** | [https://d1zo6j7gtndm50.cloudfront.net/api/status](https://d1zo6j7gtndm50.cloudfront.net/api/status) | Queries private RDS PostgreSQL 16 over TLS |
| **Web & API (Direct ALB)** | [http://k8s-prod-node3tie-c377066ff7-1636040045.ap-southeast-2.elb.amazonaws.com](http://k8s-prod-node3tie-c377066ff7-1636040045.ap-southeast-2.elb.amazonaws.com) | Public ALB Ingress (`/` → `web:3000`, `/api` → `api:3001`) |
| **ArgoCD UI (ALB)** | [http://k8s-argocd-argocdse-7697cc1fbb-2071887725.ap-southeast-2.elb.amazonaws.com](http://k8s-argocd-argocdse-7697cc1fbb-2071887725.ap-southeast-2.elb.amazonaws.com) | Username: `admin` (`kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" \| base64 -d`) |

---

## Architecture Overview

- **GitOps-First EKS**: Terraform provisions the AWS infrastructure (VPC, EKS, RDS, ECR, CloudFront, IRSA roles) and installs **only ArgoCD** plus a `root-apps` bootstrap `Application` pointing to `infra/argocd/`.
- **Two ArgoCD `ApplicationSet`s**:
  1. **`cluster-addons`** ([cluster-addons.yaml](infra/argocd/cluster-addons.yaml)): Manages `aws-load-balancer-controller`, `metrics-server`, `aws-for-fluent-bit`, and `kube-prometheus-stack` (Prometheus, Grafana, Alertmanager).
  2. **`cluster-application`** ([cluster-application.yaml](infra/argocd/cluster-application.yaml)): Manages the `node-3tier-prod` Helm release ([infra/helm/node-3tier](infra/helm/node-3tier)).
- **Database & Backups**: Private RDS PostgreSQL 16 in isolated DB subnets (no public IP), accessible only from EKS security groups over TLS (`DB_SSL=true`), with AWS-managed automated daily snapshots and Point-in-Time Recovery (PITR).
- **Ingress & CDN**: AWS Load Balancer Controller exposes `argocd-server` and `node-3tier-prod-ingress` (`/` → `web:3000`, `/api` → `api:3001`) via internet-facing ALBs, fronted by CloudFront (`PriceClass_100`) for edge TLS termination and caching.
- **Observability**: `/healthz`, `/readyz`, `prom-client` `/metrics` (counters, HTTP duration histograms, and Node.js runtime metrics), and structured JSON logs on both `web` and `api`; Fluent Bit ships container logs to CloudWatch Logs; Prometheus `ServiceMonitor` & `PrometheusRule` alert on 5xx errors and pod restarts.

---

## Repository Structure

```text
.
├── api/                              # Express API tier (/healthz, /readyz, /metrics, DB_SSL, tests, Dockerfile)
├── web/                              # Express/Jade Web tier (/healthz, /readyz, /metrics, tests, Dockerfile)
├── infra/
│   ├── terraform/
│   │   ├── modules/node-3tier/       # Reusable AWS module (VPC, EKS, RDS, ECR, CloudFront, IRSA, ArgoCD)
│   │   └── environments/prod/        # Prod environment configuration (ap-southeast-2)
│   ├── helm/node-3tier/              # App Helm chart (Deployments, HPA, PDB, Ingress, ServiceMonitor, PrometheusRule)
│   └── argocd/                       # GitOps ApplicationSets (cluster-addons.yaml, cluster-application.yaml)
├── scripts/
│   └── validate.sh                   # Full local lint, test, Terraform & Helm validation suite
├── .github/workflows/ci-cd.yml       # GitHub Actions CI/CD (test, lint, IaC validate, ECR push, GitOps bump)
├── docs/architecture.md              # Architecture & CI/CD Mermaid diagrams + design summary
└── docker-compose.yml                # Local stack (Postgres, Redis, API, Web)
```

---

## Quick Start (Local Development & Validation)

1. **Run all lint, unit tests, Terraform & Helm checks**:
   ```sh
   ./scripts/validate.sh
   ```
   Or individually:
   ```sh
   (cd api && npm install && npm run lint && npm test)
   (cd web && npm install && npm run lint && npm test)
   ```

2. **Start the local 3-tier stack**:
   ```sh
   docker compose up -d --build
   ```
   - Web: `http://localhost:3000` (`/healthz`, `/readyz`, `/metrics`)
   - API: `http://localhost:3001` (`/healthz`, `/readyz`, `/metrics`, `/api/status`)

---

## Production Deployment (AWS + GitOps)

1. **Provision infrastructure & ArgoCD**:
   ```sh
   terraform -chdir=infra/terraform/environments/prod init
   terraform -chdir=infra/terraform/environments/prod apply
   ```
2. **Configure ArgoCD repository credentials** (for private Git repo sync):
   Add a repository `Secret` in the `argocd` namespace labeled `argocd.argoproj.io/secret-type: repository`.
3. **Sync & Verify**:
   ArgoCD's `root-apps` automatically syncs `cluster-addons` and `cluster-application`:
   ```sh
   kubectl get applicationsets,applications -n argocd
   kubectl get ingress -A
   kubectl get pods -n prod
   ```

---

## CI/CD Pipeline (GitHub Actions)

Defined in [.github/workflows/ci-cd.yml](.github/workflows/ci-cd.yml):
- **`test-and-validate`** (all pushes & PRs): Runs `npm run lint` + `npm test` for `api` and `web`, `bash -n` on shell scripts, `terraform fmt -check`, `terraform validate`, `helm lint`, and `helm template`.
- **`build-and-gitops-sync`** (pushes to `main`): When `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` repository secrets are configured, builds & pushes `node-3tier-web` and `node-3tier-api` images to ECR and bumps the image tag in [infra/helm/node-3tier/values.yaml](infra/helm/node-3tier/values.yaml) for ArgoCD to deploy.

---

## Architecture & Design

See [docs/architecture.md](docs/architecture.md) for the full system diagram, CI/CD flow, security boundaries, and failure-handling details, and [docs/interview-guide.md](docs/interview-guide.md) for the complete interview Q&A and code walkthrough (health checks, metrics, and unit tests).

---

## Security, High Availability & Possible Enhancements

The current `prod` deployment is **cost-optimized / AWS Free Tier friendly** (`3 × t3.small`, single-AZ `db.t3.micro`, 1 NAT Gateway, `PriceClass_100`). It includes private DB subnet isolation, RDS TLS (`DB_SSL=true`), non-root pods (`runAsUser: 100`), IRSA, multi-AZ EKS nodes, HPA, PDB, `topologySpreadConstraints`, and least-privilege ECR CI credentials.

For a full enterprise production environment, the following enhancements are recommended:

| Area | Current State (Cost-Optimized) | Recommended Enterprise Enhancement |
| --- | --- | --- |
| **RDS High Availability & Backups** | Single-AZ `db.t3.micro` (`db_multi_az = false`), 1-day Free Tier retention | Enable **`db_multi_az = true`**, larger instance (`db.t3.medium`+), and **7–35 day** backup retention |
| **NAT Gateway** | 1 NAT Gateway (single-AZ egress SPOF) | Deploy **1 NAT Gateway per AZ** |
| **End-to-End TLS & Edge Security** | CloudFront `PriceClass_100` terminates HTTPS; CloudFront → ALB & ArgoCD UI use HTTP (`port 80`), and ALB is directly reachable | Upgrade to **`PriceClass_All`**, add **Route 53 + ACM TLS** on ALBs, restrict ALB SG to **CloudFront managed prefix list**, attach **AWS WAF**, and restrict ArgoCD UI (VPN/IP allowlist + SSO) |
| **Observability Retention** | 7-day CloudWatch & Prometheus retention | **30–90 day** retention + **Amazon Managed Prometheus / Grafana** for long-term capacity planning |
| **Secrets & TLS Verification** | DB password in Terraform vars / K8s Secret, `rejectUnauthorized: false` in `api/app.js`, static IAM keys in GitHub Secrets | Store DB password in **AWS Secrets Manager + External Secrets Operator**, verify the **RDS CA cert**, and switch GitHub Actions to **IAM OIDC (`role-to-assume`)** |
| **IAM & Pod Isolation** | Broad AWS managed policies for ALB Controller & Fluent Bit IRSA; no `NetworkPolicy` | Scope IRSA roles to minimal custom IAM policies and add Kubernetes **`NetworkPolicy`** rules across `prod`, `monitoring`, and `argocd` |
| **Node Pod Density** | `t3.small` capped at 11 pods/node (`kubelet --max-pods=11`) | Use **`t3.medium`+** or **Karpenter** (with VPC CNI prefix delegation on new nodes) for higher pod density during rolling updates |
| **Terraform Delivery Pipeline** | CI runs `terraform fmt -check` & `validate` only; `apply` is run manually from CLI | Adopt **Atlantis** (PR-driven `atlantis plan` / `atlantis apply` with locks) or **GitHub Actions (`plan` on PR + OIDC `apply` on `main` with Environment approval)** / **Terraform Cloud** |
