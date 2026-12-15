#!/usr/bin/env sh
# Dump the Postgres database to ./backups/finolo-<timestamp>.sql.gz and keep the 14 newest.
# Restore:  gunzip -c backups/finolo-XXXX.sql.gz | docker compose exec -T db psql -U finolo -d finolo
set -eu
cd "$(dirname "$0")/.."

mkdir -p backups
[ -n "$(docker compose ps -q db 2>/dev/null)" ] || { echo "db is not running"; exit 1; }

file="backups/finolo-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"
docker compose exec -T db pg_dump -U finolo -d finolo --no-owner | gzip > "$file"
echo "Backup written: $file"

find backups -name 'finolo-*.sql.gz' -type f | sort -r | tail -n +15 | xargs -r rm --
