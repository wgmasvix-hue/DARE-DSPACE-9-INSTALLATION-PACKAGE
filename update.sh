#!/usr/bin/env bash
# Pulls the latest engine code, regenerates config from the (unchanged)
# institution values in .env, and redeploys. Institution-specific files
# (.env, branding/ other than default/) are never touched by git — only
# the engine itself (docker-compose.yml, config/*.template, scripts/, etc.)
# gets updated.
#
# Usage: ./update.sh [branch]   (defaults to main)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

GREEN='\033[0;32m'; NC='\033[0m'
info() { echo -e "${GREEN}[INFO]${NC}  $*"; }

BRANCH="${1:-main}"

[[ -d .git ]] || { echo "[ERROR] Not a git checkout — clone the repo instead of downloading a tarball if you want to use ./update.sh." >&2; exit 1; }
[[ -f .env ]] || { echo "[ERROR] .env not found — run ./install.sh first." >&2; exit 1; }

info "Pulling latest engine code (branch: $BRANCH)..."
git fetch origin "$BRANCH"
git checkout "$BRANCH"
git pull --ff-only origin "$BRANCH"

info "Regenerating config from .env..."
scripts/generate-config.sh

info "Rebuilding and redeploying..."
docker compose up -d --build --remove-orphans

info "Update complete. Check status with: docker compose ps"
