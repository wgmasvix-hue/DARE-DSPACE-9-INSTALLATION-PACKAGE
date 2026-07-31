#!/usr/bin/env bash
# Creates or resets the DSpace administrator account against an already
# running backend — no redeploy needed. Non-interactive when ADMIN_EMAIL
# and ADMIN_PASS are both set (via .env or the environment), otherwise
# prompts.
#
# Usage: scripts/create-admin.sh
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

[[ -f .env ]] && { set -a; source .env; set +a; }

GREEN='\033[0;32m'; RED='\033[0;31m'; NC='\033[0m'
info()  { echo -e "${GREEN}[INFO]${NC}  $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

DSPACE_CID=$(docker compose ps -q dspace 2>/dev/null)
if [[ -z "$DSPACE_CID" ]]; then
  error "The 'dspace' service is not running. Start it first: docker compose up -d"
fi

if [[ -z "${ADMIN_EMAIL:-}" ]]; then
  read -rp "  Admin email address : " ADMIN_EMAIL
fi
if [[ -z "${ADMIN_FIRST_NAME:-}" ]]; then
  read -rp "  First name          : " ADMIN_FIRST_NAME
fi
if [[ -z "${ADMIN_LAST_NAME:-}" ]]; then
  read -rp "  Last name           : " ADMIN_LAST_NAME
fi
if [[ -z "${ADMIN_PASS:-}" ]]; then
  read -rsp "  Admin password      : " ADMIN_PASS
  echo ""
  read -rsp "  Confirm password    : " ADMIN_PASS2
  echo ""
  [[ "$ADMIN_PASS" == "$ADMIN_PASS2" ]] || error "Passwords do not match."
fi

# NOTE: create-administrator MUST be run with command-line flags, not by
# piping answers over stdin. DSpace's interactive prompt reads from the
# terminal via System.console(), which is null when stdin is not a TTY
# (e.g. a here-doc or a non-interactive installer), causing:
#   NullPointerException: Cannot invoke "java.io.Console.readLine()" ... console is null
# Passing -e -f -l -c -p makes DSpace skip the console prompt entirely.
if docker exec "$DSPACE_CID" /dspace/bin/dspace user --list 2>/dev/null | grep -q "$ADMIN_EMAIL"; then
  docker exec "$DSPACE_CID" /dspace/bin/dspace user --modify \
    --email "$ADMIN_EMAIL" --newPassword "$ADMIN_PASS"
  info "Admin password updated for $ADMIN_EMAIL"
else
  docker exec "$DSPACE_CID" /dspace/bin/dspace create-administrator \
    -e "$ADMIN_EMAIL" \
    -f "${ADMIN_FIRST_NAME:-Repository}" \
    -l "${ADMIN_LAST_NAME:-Admin}" \
    -c en \
    -p "$ADMIN_PASS"
  info "Administrator created: $ADMIN_EMAIL"
fi
