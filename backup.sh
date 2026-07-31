#!/usr/bin/env bash
# Backs up the database and assetstore (uploaded files) to backups/.
# Usage: ./backup.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

[[ -f .env ]] && { set -a; source .env; set +a; }
POSTGRES_USER="${POSTGRES_USER:-dspace}"
POSTGRES_DB="${POSTGRES_DB:-dspace}"

GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'
info()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

PG_CID=$(docker compose ps -q postgres 2>/dev/null)
DS_CID=$(docker compose ps -q dspace 2>/dev/null)
[[ -n "$PG_CID" ]] || error "The 'postgres' service is not running. Start it first: docker compose up -d"
[[ -n "$DS_CID" ]] || error "The 'dspace' service is not running. Start it first: docker compose up -d"

DEST="backups/backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$DEST"

info "Backing up database..."
docker exec "$PG_CID" pg_dump -U "$POSTGRES_USER" "$POSTGRES_DB" | gzip > "$DEST/db.sql.gz"

info "Backing up assetstore (uploaded files)..."
docker exec "$DS_CID" tar czf - -C /dspace assetstore > "$DEST/assetstore.tar.gz"

echo ""
info "Backup complete: $DEST"
du -sh "$DEST"/* | sed 's/^/  /'
echo ""
echo "Restore with: ./restore.sh $DEST"
