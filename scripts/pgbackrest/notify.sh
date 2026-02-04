#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 3 ]]; then
  cat <<'USAGE' >&2
Usage: scripts/pgbackrest/notify.sh <node> <action> <exit_code> [context]

Example:
  scripts/pgbackrest/notify.sh remote-db "full backup" 1 "See pgbackrest/logs/remote-db/cron-full.log"
USAGE
  exit 64
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"
ENV_FILE="${ROOT_DIR}/.env"

if [[ -f "${ENV_FILE}" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "${ENV_FILE}"
  set +a
fi

NODE="$1"
ACTION="$2"
EXIT_CODE="$3"
CONTEXT="${4:-}"

TOKEN="${TELEGRAM_BOT_TOKEN:-}"
CHAT_ID="${TELEGRAM_CHAT_ID:-}"

if [[ -z "${TOKEN}" || -z "${CHAT_ID}" ]]; then
  exit 0
fi

HOSTNAME="$(hostname -f 2>/dev/null || hostname || echo "unknown-host")"
TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S %Z')"

MESSAGE="pgBackRest ${ACTION} failed on ${HOSTNAME}
stanza: ${NODE}
exit code: ${EXIT_CODE}
time: ${TIMESTAMP}"

if [[ -n "${CONTEXT}" ]]; then
  MESSAGE+=$'\n'"${CONTEXT}"
fi

curl -sS --max-time 10 -X POST "https://api.telegram.org/bot${TOKEN}/sendMessage" \
  -d "chat_id=${CHAT_ID}" \
  --data-urlencode "text=${MESSAGE}" \
  -d "disable_web_page_preview=true" >/dev/null 2>&1 || true
