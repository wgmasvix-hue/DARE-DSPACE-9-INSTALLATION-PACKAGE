#!/usr/bin/env bash
# Stops and removes this DSpace 9 deployment.
#
# Usage:
#   ./uninstall.sh              # stop + remove containers, KEEP all data
#   ./uninstall.sh --purge      # also delete the database/assetstore/Solr
#                                # volumes — IRREVERSIBLE, asks for confirmation
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

[[ -f .env ]] && { set -a; source .env; set +a; }

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
info() { echo -e "${GREEN}[INFO]${NC}  $*"; }

PURGE=0
[[ "${1:-}" == "--purge" ]] && PURGE=1

if [[ "$PURGE" == 1 ]]; then
  echo -e "${RED}This will permanently delete the database, assetstore and Solr index"
  echo -e "for ${INSTITUTION_NAME:-this deployment}. This cannot be undone.${NC}"
  echo ""
  read -rp "Type the institution's short name (${INSTITUTION_SHORT_NAME:-?}) to confirm: " confirm
  if [[ "$confirm" != "${INSTITUTION_SHORT_NAME:-}" ]]; then
    echo "Confirmation did not match — aborting. Nothing was removed."
    exit 1
  fi
  info "Removing containers and volumes..."
  docker compose down --remove-orphans --volumes
  info "Removed, including all data."
else
  info "Stopping and removing containers (data volumes are kept)..."
  docker compose down --remove-orphans
  echo -e "${YELLOW}Data volumes were kept.${NC} Restart with: docker compose up -d"
  echo "To also delete all data: ./uninstall.sh --purge"
fi
