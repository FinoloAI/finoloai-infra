#!/usr/bin/env sh
# Pull the configured images and (re)start the stack with zero manual steps.
# Run on the server from the finoloai-infra checkout:   ./scripts/deploy.sh
# Optional: APP_TAG=sha-abc1234 WEB_TAG=sha-def5678 ./scripts/deploy.sh
set -eu
cd "$(dirname "$0")/.."

[ -f .env ] || { echo ".env not found (copy .env.example and fill it in)"; exit 1; }

echo "==> Backing up the database first"
./scripts/backup-db.sh || echo "(no running database to back up yet)"

echo "==> Pulling images"
docker compose pull

echo "==> Starting services (the api container runs migrations on start)"
docker compose up -d --remove-orphans

echo "==> Waiting for the API to become healthy"
for _ in $(seq 1 40); do
  status=$(docker inspect -f '{{.State.Health.Status}}' "$(docker compose ps -q api)" 2>/dev/null || echo starting)
  [ "$status" = healthy ] && break
  sleep 3
done
[ "$status" = healthy ] || { echo "API did not become healthy"; docker compose logs --tail 80 api; exit 1; }

docker image prune -f >/dev/null
echo "==> Deployed. Services:"
docker compose ps
