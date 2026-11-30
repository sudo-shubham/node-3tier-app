#!/usr/bin/env bash
set -euo pipefail

TIER="${1:-}"
REPLICAS="${2:-}"
MODE="${3:-eks}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

if [[ -z "$TIER" || -z "$REPLICAS" ]] || [[ "$TIER" != "web" && "$TIER" != "api" ]]; then
  echo "Usage: $0 <web|api> <replicas> [local|eks]" >&2
  exit 1
fi

if [[ "$MODE" == "local" ]]; then
  if docker compose version >/dev/null 2>&1; then
    docker compose -f "$ROOT_DIR/docker-compose.yml" up -d --scale "${TIER}=${REPLICAS}" --no-recreate
  else
    docker-compose -f "$ROOT_DIR/docker-compose.yml" up -d --scale "${TIER}=${REPLICAS}" --no-recreate
  fi
elif [[ "$MODE" == "eks" ]]; then
  NAMESPACE="${KUBE_NAMESPACE:-default}"
  kubectl scale "deployment/node-3tier-${TIER}" --replicas="$REPLICAS" -n "$NAMESPACE"
  kubectl rollout status "deployment/node-3tier-${TIER}" -n "$NAMESPACE"
else
  echo "Unsupported mode: $MODE (use local or eks)" >&2
  exit 1
fi
