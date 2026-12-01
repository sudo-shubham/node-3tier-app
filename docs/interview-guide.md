# 3-Tier Node.js EKS + GitOps — Complete Project & Interview Guide

This document covers the full AWS + EKS + GitOps architecture, common interview questions with answers, and a code-level walkthrough of the health endpoints, Prometheus metrics, and unit tests.

---

## 1. Architecture Summary

- **AWS Region & Account**: `ap-southeast-2` (`937370810720`)
- **Edge & Ingress**:
  - **Amazon CloudFront** (`PriceClass_100`) provides HTTPS termination and edge caching at `https://d1zo6j7gtndm50.cloudfront.net/`.
  - **AWS Load Balancer Controller** (IRSA) provisions internet-facing ALBs (`target-type: ip`) for `node-3tier-prod-ingress` (`/` → `web:3000`, `/api` → `api:3001`) and `argocd-server`.
- **VPC & Network Isolation (`10.0.0.0/16`, 2 AZs)**:
  - **Public Subnets** (`kubernetes.io/role/elb=1`, `kubernetes.io/cluster/node-3tier-prod-eks=shared`): ALBs + 1 NAT Gateway.
  - **Private App Subnets** (`kubernetes.io/role/internal-elb=1`): EKS worker nodes (`3 × t3.small`, `min_size = 2`, `max_size = 6`).
  - **Private DB Subnets**: Isolated subnet group (`node-3tier-prod-db-subnet-group`) with no Internet Gateway or NAT route.
- **Database**: RDS PostgreSQL 16 (`db.t3.micro`, `publicly_accessible = false`, `storage_encrypted = true`), reachable only on TCP `5432` from EKS node/cluster security groups over TLS (`DB_SSL=true`), with automated daily snapshots + Point-in-Time Recovery (PITR).
- **GitOps (App-of-Apps)**:
  - **Terraform** (remote state in `s3://node-3tier-tfstate-937370810720/prod/terraform.tfstate` with native `use_lockfile = true`) installs **only ArgoCD** (`10.20.2` / `v3.6.3`) and one `root-apps` bootstrap `Application`.
  - **ArgoCD** manages everything else on EKS via two `ApplicationSet`s:
    - `cluster-addons`: `aws-load-balancer-controller`, `metrics-server`, `aws-for-fluent-bit`, `kube-prometheus-stack`
    - `cluster-application`: `node-3tier-prod` Helm chart
- **CI/CD**: GitHub Actions runs lint, unit tests, `bash -n`, `terraform fmt -check`, `terraform validate`, `helm lint`, and `helm template`; on `main`, builds & pushes images to ECR using least-privilege IAM user `node-3tier-prod-github-actions` and bumps image tags in `infra/helm/node-3tier/values.yaml`.

---

## 2. Health Endpoints (`/healthz` & `/readyz`)

Separating **liveness** (`/healthz`) from **readiness** (`/readyz`) prevents Kubernetes from restarting pods unnecessarily when a downstream dependency (like RDS) has a brief hiccup.

### API Tier (`api/app.js`)

```js
// Liveness probe
app.get('/healthz', function(req, res) {
  res.status(200).json({ status: 'ok', service: 'api' });
});

// Readiness probe (checks DB connectivity)
app.get('/readyz', function(req, res) {
  getPool().query('SELECT 1', function(err) {
    if (err) {
      return res.status(503).json({ status: 'not_ready', error: err.message });
    }
    res.status(200).json({ status: 'ready', service: 'api' });
  });
});
```

- **`GET /healthz`**: Always returns `200` if the Express event loop is responsive. Kubernetes restarts the pod only if this fails.
- **`GET /readyz`**: Runs `SELECT 1` against the singleton `pg.Pool` (`getPool()`). Returns `503` if RDS is unreachable, which removes the pod from Service/ALB endpoints without killing the container.
- **`getPool()` TLS support**: Uses `ssl: process.env.DB_SSL === 'true' ? { rejectUnauthorized: false } : false` because RDS PostgreSQL 16 enforces encrypted connections (`pg_hba.conf`).

### Web Tier (`web/app.js`)

```js
// Health & readiness probes for Kubernetes/ALB
app.get('/healthz', function(req, res) {
  res.status(200).json({ status: 'ok', service: 'web' });
});

app.get('/readyz', function(req, res) {
  res.status(200).json({ status: 'ready', service: 'web' });
});
```

- Both return `200` JSON immediately. The ALB Ingress also uses `alb.ingress.kubernetes.io/healthcheck-path: /healthz` for target group health checks.

---

## 3. Prometheus Metrics (`/metrics`)

Both services expose Prometheus text exposition format (`text/plain; version=0.0.4`) without heavy native dependencies, scraped by `kube-prometheus-stack` via `ServiceMonitor` ([infra/helm/node-3tier/templates/monitoring-crds.yaml](monitoring-crds.yaml)).

### API Tier (`api/app.js`)

```js
var metrics = {
  requestsTotal: 0,
  errorsTotal: 0,
  startedAt: Date.now()
};

// Structured JSON request logging to stdout for centralized log collection
app.use(function(req, res, next) {
  var start = Date.now();
  res.on('finish', function() {
    metrics.requestsTotal += 1;
    if (res.statusCode >= 500) {
      metrics.errorsTotal += 1;
    }
    console.log(JSON.stringify({
      timestamp: new Date().toISOString(),
      service: 'api',
      method: req.method,
      path: req.originalUrl,
      status: res.statusCode,
      duration_ms: Date.now() - start
    }));
  });
  next();
});

// Prometheus-compatible metrics endpoint
app.get('/metrics', function(req, res) {
  var uptimeSec = Math.floor((Date.now() - metrics.startedAt) / 1000);
  res.set('Content-Type', 'text/plain; version=0.0.4');
  res.status(200).send(
    '# HELP api_http_requests_total Total HTTP requests\n' +
    '# TYPE api_http_requests_total counter\n' +
    'api_http_requests_total ' + metrics.requestsTotal + '\n' +
    '# HELP api_http_errors_total Total HTTP 5xx responses\n' +
    '# TYPE api_http_errors_total counter\n' +
    'api_http_errors_total ' + metrics.errorsTotal + '\n' +
    '# HELP api_uptime_seconds Process uptime in seconds\n' +
    '# TYPE api_uptime_seconds gauge\n' +
    'api_uptime_seconds ' + uptimeSec + '\n'
  );
});
```

- **How it works**: Middleware hooks `res.on('finish')` to increment `requestsTotal` (and `errorsTotal` when `statusCode >= 500`) and logs structured JSON to `stdout` (shipped to CloudWatch by Fluent Bit).
- **`/metrics` output**: Exposes `api_http_requests_total` (counter), `api_http_errors_total` (counter), and `api_uptime_seconds` (gauge). `web/app.js` implements the same pattern with `web_http_requests_total`, `web_http_errors_total`, and `web_uptime_seconds` inside its `morgan` logger callback.

---

## 4. Unit Tests Walkthrough (`node:test` + `node:assert/strict`)

Both `api` and `web` use Node 20's built-in `node:test` runner and bind an ephemeral local port (`0` on `127.0.0.1`) so tests run fast with zero external DB or network dependencies.

### Shared Helper (`startServer`)

```js
function startServer(expressApp) {
  return new Promise((resolve) => {
    const server = http.createServer(expressApp);
    server.listen(0, '127.0.0.1', () => {
      const addr = server.address();
      resolve({ server, url: `http://127.0.0.1:${addr.port}` });
    });
  });
}
```
- Binds Express to port `0` (OS-assigned free port) on `127.0.0.1` and resolves `{ server, url }` so tests can run real HTTP `fetch()` calls and cleanly `server.close()` in `finally`.

### API Tests (`api/test/app.test.js`)

1. **`GET /healthz returns 200 ok`**:
   ```js
   test('GET /healthz returns 200 ok', async () => {
     const { server, url } = await startServer(app);
     try {
       const res = await fetch(`${url}/healthz`);
       assert.equal(res.status, 200);
       const body = await res.json();
       assert.equal(body.status, 'ok');
       assert.equal(body.service, 'api');
     } finally {
       server.close();
     }
   });
   ```
   Verifies the liveness endpoint returns HTTP `200` and expected JSON fields.

2. **`GET /api/status returns timestamp and request_uuid when DB succeeds`**:
   ```js
   test('GET /api/status returns timestamp and request_uuid when DB succeeds', async () => {
     app.setPool({
       query: (_sql, cb) => cb(null, { rows: [{ time: '2026-11-30T12:00:00.000Z' }] })
     });
     const { server, url } = await startServer(app);
     try {
       const res = await fetch(`${url}/api/status`);
       assert.equal(res.status, 200);
       const body = await res.json();
       assert.equal(Array.isArray(body), true);
       assert.equal(body.length, 1);
       assert.equal(body[0].time, '2026-11-30T12:00:00.000Z');
       assert.match(body[0].request_uuid, /^[0-9a-f-]{36}$/i);
     } finally {
       server.close();
     }
   });
   ```
   Injects a mock `pg.Pool` using `app.setPool(...)`, simulates a successful `SELECT now() as time` query, and verifies the response array includes `time` and a valid UUID v4 `request_uuid`.

3. **`GET /api/status returns 500 when DB query fails`**:
   ```js
   test('GET /api/status returns 500 when DB query fails', async () => {
     app.setPool({
       query: (_sql, cb) => cb(new Error('connection refused'))
     });
     const { server, url } = await startServer(app);
     try {
       const res = await fetch(`${url}/api/status`);
       assert.equal(res.status, 500);
       const body = await res.json();
       assert.equal(body.error, 'Database query failed');
     } finally {
       server.close();
     }
   });
   ```
   Simulates a Postgres failure (`connection refused`) and verifies `/api/status` returns `500` with a sanitized JSON error message (without leaking stack traces).

4. **`GET /metrics exposes Prometheus metrics`**:
   ```js
   test('GET /metrics exposes Prometheus metrics', async () => {
     const { server, url } = await startServer(app);
     try {
       const res = await fetch(`${url}/metrics`);
       assert.equal(res.status, 200);
       const text = await res.text();
       assert.match(text, /api_http_requests_total/);
       assert.match(text, /api_uptime_seconds/);
     } finally {
       server.close();
     }
   });
   ```
   Verifies `/metrics` returns `200` and includes Prometheus counter/gauge names.

### Web Tests (`web/test/app.test.js`)

1. **`GET /healthz and /readyz return 200`**:
   ```js
   test('GET /healthz and /readyz return 200', async () => {
     const app = require('../app');
     const { server, url } = await startServer(app);
     try {
       const healthRes = await fetch(`${url}/healthz`);
       assert.equal(healthRes.status, 200);
       const healthBody = await healthRes.json();
       assert.equal(healthBody.status, 'ok');
       assert.equal(healthBody.service, 'web');

       const readyRes = await fetch(`${url}/readyz`);
       assert.equal(readyRes.status, 200);
       const readyBody = await readyRes.json();
       assert.equal(readyBody.status, 'ready');
     } finally {
       server.close();
     }
   });
   ```
   Validates both Kubernetes probes on the web tier.

2. **`GET / renders response from API tier`**:
   ```js
   test('GET / renders response from API tier', async () => {
     const mockApi = http.createServer((req, res) => {
       if (req.url === '/api/status') {
         res.writeHead(200, { 'Content-Type': 'application/json' });
         res.end(JSON.stringify([{ time: '2026-11-30T12:00:00Z', request_uuid: '11111111-2222-3333-4444-555555555555' }]));
         return;
       }
       res.writeHead(404);
       res.end();
     });

     await new Promise((resolve) => mockApi.listen(0, '127.0.0.1', resolve));
     const apiPort = mockApi.address().port;
     process.env.API_HOST = `http://127.0.0.1:${apiPort}`;

     delete require.cache[require.resolve('../routes/index')];
     delete require.cache[require.resolve('../app')];
     const app = require('../app');
     const { server, url } = await startServer(app);

     try {
       const res = await fetch(`${url}/`);
       assert.equal(res.status, 200);
       const html = await res.text();
       assert.match(html, /3tier App/);
       assert.match(html, /11111111-2222-3333-4444-555555555555/);
     } finally {
       server.close();
       mockApi.close();
     }
   });
   ```
   Spins up a mock HTTP API server, sets `API_HOST`, clears Node's `require.cache` so `routes/index.js` picks up the new `API_HOST`, and verifies `GET /` renders the Jade template with the mocked `request_uuid`.

---

## 5. Potential Interview Q&A

**Q1: How is the database isolated from the internet, and how do the EKS pods reach it?**
- RDS sits in `private_db` subnets with `publicly_accessible = false` and no IGW/NAT route. Its Security Group only allows TCP `5432` from `aws_security_group.eks_nodes` and `aws_eks_cluster.main.vpc_config[0].cluster_security_group_id`. RDS enforces TLS, and the API connects with `DB_SSL=true`.

**Q2: Why did you install only ArgoCD via Terraform and everything else via ArgoCD?**
- Terraform is best for **AWS infrastructure** (VPC, EKS, RDS, IAM/IRSA, CloudFront), while ArgoCD is best for **Kubernetes workloads** (drift detection, `selfHeal`, `prune`, visual sync status). Terraform bootstraps ArgoCD + `root-apps`, and two `ApplicationSet`s (`cluster-addons` and `cluster-application`) declaratively manage all add-ons and the 3-tier app from Git YAML.

**Q3: Why did you remove the Kubernetes `CronJob` and S3 backup bucket?**
- RDS automated backups take storage-level daily snapshots and continuously archive WAL logs to AWS-managed S3 for Point-in-Time Recovery (PITR) without putting `pg_dump` CPU/I/O load on `db.t3.micro`. Keeping a `CronJob` + S3 bucket was redundant for this workload.

**Q4: How do you achieve zero-downtime deployments and survive node failures?**
- `web` and `api` run `minReplicas = 2` (HPA `2–10`), `topologySpreadConstraints` across AZs, `PodDisruptionBudget` (`minAvailable: 1`), `RollingUpdate` (`maxUnavailable: 0, maxSurge: 1`), and `/healthz` + `/readyz` probes so traffic only routes to pods passing DB/app readiness.

**Q5: What real-world operational issues did you hit on `t3.small` EKS nodes and K8s 1.37?**
1. **VPC CNI Pod Limit**: `t3.small` defaults to 11 pods/node (`33` max across 3 nodes), causing `Too many pods` during rolling updates and Helm hooks. Fixed by temporarily scaling to 4 nodes for the ArgoCD `v3.6.3` upgrade, disabling `kube-prometheus-stack` `admissionWebhooks` hook jobs, and enabling `ENABLE_PREFIX_DELEGATION=true` on `aws-node` for future nodes.
2. **ArgoCD Diff on K8s 1.37**: `ServerSideApply=true` triggered structured merge diff errors on `.status.terminatingReplicas`. Fixed by upgrading to ArgoCD `v3.6.3`, setting `ServerSideDiff=false`, and removing `ServerSideApply=true` on Deployment add-ons.
3. **RDS TLS & Security Group**: EKS managed node groups use the cluster SG rather than a custom SG unless specified via launch template, and RDS Postgres 16 requires SSL (`DB_SSL=true`).

**Q6: How does Terraform state locking work without DynamoDB?**
- Using Terraform `1.10+` (`v1.17.2` locally, `1.11.0` in CI), the `s3` backend supports `use_lockfile = true`, which writes a `.tflock` object directly in S3 using conditional writes — removing the need for a DynamoDB lock table.

**Q7: How does your CI/CD pipeline avoid an infinite loop when bumping `values.yaml`?**
- When `build-and-gitops-sync` commits the new ECR image tag to `infra/helm/node-3tier/values.yaml` and pushes to `main`, `.github/workflows/ci-cd.yml` has `paths-ignore: ["infra/helm/node-3tier/values.yaml"]`, so that automated commit does not re-trigger CI.

**Q8: What would you upgrade for a full enterprise production environment?**
- Multi-AZ RDS (`db_multi_az = true`) + 7–35 day retention, 1 NAT Gateway per AZ, AWS Secrets Manager + External Secrets Operator + strict RDS CA verification (`rejectUnauthorized: true`), GitHub Actions OIDC (`role-to-assume`) instead of static IAM keys, Route 53 + ACM TLS on ALBs + AWS WAF + CloudFront prefix-list SG restriction, Kubernetes `NetworkPolicy`, Karpenter on `t3.medium`+ nodes, and Atlantis for PR-based Terraform `plan`/`apply`.
