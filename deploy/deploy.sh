#!/usr/bin/env bash
set -Eeuo pipefail

# REPO_ROOT can be given when this script runs from a copy (the workflow runs the newest
# version from origin/main, so a fix to this script applies to the deploy that brings it).
REPO_ROOT="${REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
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

mkdir -p "$REPO_ROOT/storage/tranco" "$REPO_ROOT/storage/backups" "$REPO_ROOT/storage/covers" "$REPO_ROOT/storage/cache"

rollback() {
  local exit_code=$?
  echo "ERROR: Deploy failed (exit $exit_code) at $NEW_REV." >&2
  if [[ "$NEW_REV" != "$PREV_REV" && "${SKIP_GIT_PULL:-0}" != "1" ]]; then
    echo "Rolling back to $PREV_REV..." >&2
    git reset --hard "$PREV_REV"
    export GIT_REVISION="${PREV_REV:0:12}"
    compose build web || true
    compose up -d --remove-orphans db web scheduler || true
  fi
  exit "$exit_code"
}
trap rollback ERR

echo "[deploy] Building risingsites @ $GIT_REVISION..."
compose up -d db
compose build web
compose up -d --remove-orphans web
# The scheduler (monthly data update) restarts on the new image too; a run in progress is
# picked up again on its next start, since each step skips work that is already done.
compose up -d scheduler || echo "[deploy] WARNING: scheduler did not start" >&2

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

# Articles kept as files in db/articles/ (only the ones not in the database yet). Before the
# first page is opened, so the cached homepage already lists them.
compose exec -T web bin/rails articles:import || echo "[deploy] WARNING: article import failed" >&2

# The first homepage after a deploy may be built from scratch (counts over 1M sites), so
# give it time and a few tries; it is cached afterwards.
echo "[deploy] Smoke checking https://${APP_HOST}/ via loopback..."
SMOKE_OK=0
for attempt in 1 2 3; do
  if curl -fsS --max-time 60 \
    -H "Host: ${APP_HOST}" \
    -H "X-Forwarded-Proto: https" \
    "http://${WEB_BIND}:${WEB_PORT}/" >/dev/null; then
    SMOKE_OK=1
    break
  fi
  echo "[deploy] Homepage not ready yet (try $attempt/3)..."
  sleep 5
done
if [[ "$SMOKE_OK" != "1" ]]; then
  echo "ERROR: homepage smoke check failed." >&2
  compose logs --tail=80 web >&2 || true
  false
fi

trap - ERR
echo "[deploy] risingsites @ $GIT_REVISION is live and healthy."

# Pages are cached per code version, so a deploy starts them cold and the first visitor to
# each language waited up to 20 s. Open the main pages in every language once, in the
# background (the deploy is already done), so visitors get the cached copy.
WARM_LOG="$REPO_ROOT/storage/warm-pages.log"
(
  for locale in "" en ja ko ru es; do
    # The boards' second sort order is a link on every board, so it is warmed too.
    for page in "" boards trending yearly new top monetized categories countries monthly weekly compare \
      "trending?sort=visits" "yearly?sort=visits" "new?sort=newest" "monetized?sort=growth"; do
      path="/${locale}${locale:+${page:+/}}${page}"
      curl -fsS -o /dev/null --max-time 120 -A "risingsites-warmup" -w "%{http_code} %{time_total}s ${path}\n" \
        -H "Host: ${APP_HOST}" -H "X-Forwarded-Proto: https" \
        "http://${WEB_BIND}:${WEB_PORT}${path}" || echo "failed ${path}"
    done
  done
  # Past monthly reports, for the ones nobody has opened yet.
  compose exec -T scheduler bin/rails runner 'CacheWarmer.archive(log: ->(m) { puts m })'
  echo "done $(date -u +%FT%TZ)"
) >"$WARM_LOG" 2>&1 </dev/null &
disown || true
echo "[deploy] Warming pages in the background (log: storage/warm-pages.log)."
