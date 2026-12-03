#!/usr/bin/env bash
# Uso: scripts/traefik.sh <argumentos do docker compose>
set -euo pipefail

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if ! docker network inspect proxy >/dev/null 2>&1; then
  docker network create proxy >/dev/null
fi

exec docker compose --project-directory "$RAIZ/infra/traefik" \
  -f "$RAIZ/infra/traefik/compose.yaml" "$@"
