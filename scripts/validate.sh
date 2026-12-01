#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "==> 1. Linting & testing API tier..."
(cd "$ROOT_DIR/api" && npm run lint && npm test)

echo "==> 2. Linting & testing Web tier..."
(cd "$ROOT_DIR/web" && npm run lint && npm test)

echo "==> 3. Checking shell script syntax..."
bash -n "$ROOT_DIR"/scripts/runtime/*.sh "$ROOT_DIR"/scripts/backup/*.sh "$ROOT_DIR"/scripts/validate.sh

echo "==> 4. Formatting & validating Terraform..."
terraform fmt -check -recursive "$ROOT_DIR/infra/terraform"
terraform -chdir="$ROOT_DIR/infra/terraform/environments/prod" validate

echo "==> 5. Linting & rendering Helm chart..."
helm lint "$ROOT_DIR/infra/helm/node-3tier"
helm template node-3tier "$ROOT_DIR/infra/helm/node-3tier" >/dev/null

echo "All lint, validation, and test checks passed!"
