#!/usr/bin/env bash
# Restores a backup created by ./backup.sh. REPLACES the current database
# and all uploaded files — irreversible, asks for confirmation.
# Usage: ./restore.sh [path/to/backups/backup-YYYYMMDD-HHMMSS]
#        (defaults to the most recent backup in backups/)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

[[ -f .env ]] && { set -a; source .env; set +a; }
POSTGRES_USER="${POSTGRES_USER:-dspace}"
POSTGRES_DB="${POSTGRES_DB:-dspace}"

GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'
info()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

BACKUP="${1:-}"
if [[ -z "$BACKUP" ]]; then
  BACKUP=$(ls -1d backups/backup-* 2>/dev/null | sort | tail -1)
  [[ -n "$BACKUP" ]] || error "No backups found in backups/. Create one with: ./backup.sh"
  info "No backup specified — using most recent: $BACKUP"
fi

DB_DUMP="$BACKUP/db.sql.gz"
ASSETS="$BACKUP/assetstore.tar.gz"
[[ -f "$DB_DUMP" ]] || error "Database dump not found: $DB_DUMP"
[[ -f "$ASSETS" ]]  || error "Assetstore archive not found: $ASSETS"

PG_CID=$(docker compose ps -q postgres 2>/dev/null)
[[ -n "$PG_CID" ]] || error "The 'postgres' service is not running. Start it first: docker compose up -d"

echo -e "${RED}This will REPLACE the current database and all uploaded files with:${NC}"
echo "  $BACKUP"
echo ""
read -rp "Type 'yes' to proceed: " confirm
[[ "$confirm" == "yes" ]] || { echo "Restore cancelled."; exit 0; }

info "Stopping backend and frontend while restoring..."
docker compose stop dspace angular

info "Restoring database..."
docker exec "$PG_CID" psql -U "$POSTGRES_USER" -d postgres \
  -c "DROP DATABASE IF EXISTS $POSTGRES_DB WITH (FORCE);"
docker exec "$PG_CID" psql -U "$POSTGRES_USER" -d postgres \
  -c "CREATE DATABASE $POSTGRES_DB OWNER $POSTGRES_USER;"
docker exec "$PG_CID" psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" \
  -c "CREATE EXTENSION IF NOT EXISTS pgcrypto;"
gunzip -c "$DB_DUMP" | docker exec -i "$PG_CID" psql -q -U "$POSTGRES_USER" -d "$POSTGRES_DB"

info "Restoring assetstore (uploaded files)..."
# dspace is stopped, so unpack into its assetstore volume from a throwaway
# container that shares its volumes. The backend image is already present
# locally, so nothing needs to be pulled.
DS_CID=$(docker compose ps -a -q dspace)
IMAGE=$(docker inspect "$DS_CID" --format '{{.Config.Image}}')
docker run --rm -i --volumes-from "$DS_CID" --entrypoint bash "$IMAGE" \
  -c "rm -rf /dspace/assetstore/* && tar xzf - -C /dspace" < "$ASSETS"

info "Starting services..."
docker compose start dspace angular

echo ""
info "Restore complete. The backend can take 3-5 minutes to come back up."
echo "Check with: docker compose ps"
