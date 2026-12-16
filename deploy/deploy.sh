#!/usr/bin/env bash
set -Eeuo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$REPO_ROOT/.env"
COMPOSE_FILE="$REPO_ROOT/deploy/docker-compose.yml"
LOCK_FILE="/tmp/risingsites-deploy.lock"

exec 9>"$LOCK_FILE"
flock -w 300 9

cd "$REPO_ROOT"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "ERROR: $ENV_FILE not found. Copy .env.example to .env and fill required values." >&2
  exit 1
fi

compose() {
  docker compose --env-file "$ENV_FILE" -f "$COMPOSE_FILE" "$@"
}

read_env() {
  local key="$1" default_val="$2" val
  val="$(grep -E "^${key}=" "$ENV_FILE" | tail -n 1 | cut -d= -f2- || true)"
  val="${val%\"}"
  val="${val#\"}"
  val="${val%\'}"
  val="${val#\'}"
  printf '%s' "${val:-$default_val}"
}

WEB_BIND="$(read_env WEB_BIND 127.0.0.1)"
WEB_PORT="$(read_env WEB_PORT 18080)"
APP_HOST="$(read_env APP_HOST risingsites.io)"

PREV_REV="$(git rev-parse HEAD)"

if [[ "${SKIP_GIT_PULL:-0}" != "1" ]]; then
  git fetch origin main
  git checkout main
  git pull --ff-only origin main
fi

NEW_REV="$(git rev-parse HEAD)"
export GIT_REVISION="${NEW_REV:0:12}"

mkdir -p "$REPO_ROOT/storage/tranco" "$REPO_ROOT/storage/backups" "$REPO_ROOT/storage/covers"

rollback() {
  local exit_code=$?
  echo "ERROR: Deploy failed (exit $exit_code) at $NEW_REV." >&2
  if [[ "$NEW_REV" != "$PREV_REV" && "${SKIP_GIT_PULL:-0}" != "1" ]]; then
    echo "Rolling back to $PREV_REV..." >&2
    git reset --hard "$PREV_REV"
    export GIT_REVISION="${PREV_REV:0:12}"
    compose build web || true
    compose up -d --remove-orphans db web || true
  fi
  exit "$exit_code"
}
trap rollback ERR

echo "[deploy] Building risingsites @ $GIT_REVISION..."
compose up -d db
compose build web
compose up -d --remove-orphans web

echo "[deploy] Waiting for http://${WEB_BIND}:${WEB_PORT}/up..."
HEALTH_OK=0
for _ in $(seq 1 30); do
  if curl -fsS --max-time 5 "http://${WEB_BIND}:${WEB_PORT}/up" >/dev/null 2>&1; then
    HEALTH_OK=1
    break
  fi
  sleep 2
done

if [[ "$HEALTH_OK" != "1" ]]; then
  echo "ERROR: /up healthcheck timed out." >&2
  compose logs --tail=80 web >&2 || true
  exit 1
fi

echo "[deploy] Smoke checking https://${APP_HOST}/ via loopback..."
curl -fsS --max-time 10 \
  -H "Host: ${APP_HOST}" \
  -H "X-Forwarded-Proto: https" \
  "http://${WEB_BIND}:${WEB_PORT}/" >/dev/null

trap - ERR
docker image prune -f >/dev/null 2>&1 || true
echo "[deploy] risingsites @ $GIT_REVISION is live and healthy."
