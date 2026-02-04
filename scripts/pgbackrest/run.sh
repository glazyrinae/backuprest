#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 ]]; then
  cat <<'USAGE' >&2
Usage: scripts/pgbackrest/run.sh <node> <pgBackRest args...>

Examples:
  scripts/pgbackrest/run.sh remote-db check
  scripts/pgbackrest/run.sh remote-db --type=full --log-level-console=info backup
USAGE
  exit 64
fi

NODE="$1"
shift

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_FILE="${ROOT_DIR}/config/nodes/${NODE}/pgbackrest.conf"

if [[ ! -f "${CONFIG_FILE}" ]]; then
  echo "Config not found for node '${NODE}': ${CONFIG_FILE}" >&2
  exit 66
fi

docker compose -f "${ROOT_DIR}/docker-compose.yml" run --rm \
  pgbackrest \
  --config="/etc/pgbackrest/nodes/${NODE}/pgbackrest.conf" \
  --stanza="${NODE}" \
  "$@"
