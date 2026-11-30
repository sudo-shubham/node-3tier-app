#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-local}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

if [[ "$MODE" == "local" ]]; then
  echo "Stopping local 3-tier stack..."
  if docker compose version >/dev/null 2>&1; then
    docker compose -f "$ROOT_DIR/docker-compose.yml" down
  else
    docker-compose -f "$ROOT_DIR/docker-compose.yml" down
  fi
elif [[ "$MODE" == "eks" ]]; then
  NAMESPACE="${KUBE_NAMESPACE:-default}"
  echo "Scaling down web and api deployments in namespace $NAMESPACE..."
  kubectl scale deployment/node-3tier-web deployment/node-3tier-api --replicas=0 -n "$NAMESPACE"
else
  echo "Usage: $0 [local|eks]" >&2
  exit 1
fi
