#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-local}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

if [[ "$MODE" == "local" ]]; then
  echo "Starting local 3-tier stack with PostgreSQL and Redis..."
  if docker compose version >/dev/null 2>&1; then
    docker compose -f "$ROOT_DIR/docker-compose.yml" up -d --build --remove-orphans
  else
    docker-compose -f "$ROOT_DIR/docker-compose.yml" up -d --build --remove-orphans
  fi
  echo "Web: http://localhost:3000"
  echo "API: http://localhost:3001/api/status"
elif [[ "$MODE" == "eks" ]]; then
  CLUSTER_NAME="${EKS_CLUSTER_NAME:-node-3tier-prod-eks}"
  REGION="${AWS_REGION:-us-east-1}"
  echo "Updating kubeconfig for $CLUSTER_NAME ($REGION)..."
  aws eks update-kubeconfig --name "$CLUSTER_NAME" --region "$REGION"
  helm upgrade --install node-3tier "$ROOT_DIR/infra/helm/node-3tier" --atomic --wait
else
  echo "Usage: $0 [local|eks]" >&2
  exit 1
fi
