#!/usr/bin/env bash
# =============================================================================
#  DSpace 9 Institutional Deployment Kit — Installer
#
#  Usage:
#    git clone <this-repo> dspace9 && cd dspace9
#    chmod +x install.sh
#    sudo ./install.sh                       # interactive
#    sudo ./install.sh --institution "Belvedere Teachers College" \
#         --short-name BTTC \
#         --domain repository.belvederettc.ac.zw \
#         --admin-email admin@belvederettc.ac.zw \
#         --non-interactive
#
#  Or entirely via environment variables (e.g. from a provisioning script):
#    INSTITUTION_NAME="Belvedere Teachers College" \
#    INSTITUTION_SHORT_NAME="BTTC" \
#    DOMAIN="repository.belvederettc.ac.zw" \
#    ADMIN_EMAIL="admin@belvederettc.ac.zw" \
#    ADMIN_PASS="$DSPACE_ADMIN_PASSWORD" \
#    ./install.sh --non-interactive
#
#  Re-running this in an already-installed directory reconfigures and
#  redeploys in place (safe/idempotent) — it does not touch git or pull
#  updates; that's update.sh's job.
# =============================================================================
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
info()    { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
success() { echo -e "${GREEN}[DONE]${NC}  $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }
check()   { echo -e "${GREEN}✓${NC} $*"; }

# ── 1. Parse flags ────────────────────────────────────────────────────────
NON_INTERACTIVE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --institution)     INSTITUTION_NAME="$2"; shift 2 ;;
    --short-name)       INSTITUTION_SHORT_NAME="$2"; shift 2 ;;
    --domain)            DOMAIN="$2"; shift 2 ;;
    --admin-email)       ADMIN_EMAIL="$2"; shift 2 ;;
    --admin-first-name) ADMIN_FIRST_NAME="$2"; shift 2 ;;
    --admin-last-name)  ADMIN_LAST_NAME="$2"; shift 2 ;;
    --admin-password)   ADMIN_PASS="$2"; shift 2 ;;
    --branding)          BRANDING_DIR="$2"; shift 2 ;;
    --primary-color)    PRIMARY_COLOR="$2"; shift 2 ;;
    --secondary-color)  SECONDARY_COLOR="$2"; shift 2 ;;
    --ui-port)            UI_PORT="$2"; shift 2 ;;
    --rest-port)          REST_PORT="$2"; shift 2 ;;
    --non-interactive)   NON_INTERACTIVE=1; shift ;;
    -h|--help)
      sed -n '2,25p' "$0"; exit 0 ;;
    *) error "Unknown option: $1 (see --help)" ;;
  esac
done

# ── 2. Load any existing .env (preserves the generated DB password and
#      previously-answered values on re-runs/updates) ──────────────────────
[[ -f .env ]] && { set -a; source .env; set +a; }

echo ""
echo "============================================================"
echo "       DSpace 9 Institutional Deployment Kit — Installer"
echo "============================================================"
echo ""

# ── 3. Collect institution config (interactive prompt only for what's
#      still missing after flags/.env; skipped entirely under
#      --non-interactive, which requires it all to already be set) ─────────
prompt_if_missing() {
  local varname="$1" prompt="$2" default="${3:-}"
  local current="${!varname:-}"
  if [[ -n "$current" ]]; then return; fi
  if [[ "$NON_INTERACTIVE" == 1 ]]; then
    if [[ -n "$default" ]]; then printf -v "$varname" '%s' "$default"; return; fi
    error "$varname is required under --non-interactive (pass --flag, set the env var, or put it in .env)."
  fi
  local answer
  read -rp "${prompt}
> " answer
  answer="${answer:-$default}"
  printf -v "$varname" '%s' "$answer"
  echo ""
}

prompt_if_missing INSTITUTION_NAME "Institution name:"
prompt_if_missing INSTITUTION_SHORT_NAME "Institution abbreviation:" "$(printf '%s' "$INSTITUTION_NAME" | awk '{for(i=1;i<=NF;i++) printf toupper(substr($i,1,1))}')"
prompt_if_missing DOMAIN "Repository domain (leave blank to use this server's IP address instead):" ""
prompt_if_missing ADMIN_EMAIL "Administrator email:"

DSPACE_NAME="${DSPACE_NAME:-${INSTITUTION_NAME} Institutional Repository}"

# ── 4. Docker / Docker Compose ───────────────────────────────────────────
if ! command -v docker &>/dev/null; then
  info "Installing Docker..."
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER" || true
  success "Docker installed."
fi
if ! docker compose version &>/dev/null; then
  info "Installing Docker Compose plugin..."
  sudo mkdir -p /usr/local/lib/docker/cli-plugins
  sudo curl -SL https://github.com/docker/compose/releases/download/v2.27.0/docker-compose-linux-x86_64 \
    -o /usr/local/lib/docker/cli-plugins/docker-compose
  sudo chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
fi
check "Docker"

# ── 5. Write .env ─────────────────────────────────────────────────────────
POSTGRES_PASSWORD="${POSTGRES_PASSWORD:-$(head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)}"

# Compose project names must be lowercase alphanumeric/-/_ only.
_project_slug="$(printf '%s' "${INSTITUTION_SHORT_NAME}" | tr '[:upper:]' '[:lower:]' | tr -c 'a-z0-9' '-' | sed 's/-\+/-/g; s/^-//; s/-$//')"
COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-${_project_slug:-dspace9}}"

cat > .env <<EOF
INSTITUTION_NAME=${INSTITUTION_NAME}
INSTITUTION_SHORT_NAME=${INSTITUTION_SHORT_NAME}
DSPACE_NAME=${DSPACE_NAME}

DOMAIN=${DOMAIN:-}
UI_PORT=${UI_PORT:-4000}
REST_PORT=${REST_PORT:-8080}
HANDLE_PORT=${HANDLE_PORT:-8000}

ADMIN_EMAIL=${ADMIN_EMAIL}
ADMIN_FIRST_NAME=${ADMIN_FIRST_NAME:-Repository}
ADMIN_LAST_NAME=${ADMIN_LAST_NAME:-Admin}
ADMIN_PASS=${ADMIN_PASS:-}

POSTGRES_DB=${POSTGRES_DB:-dspace}
POSTGRES_USER=${POSTGRES_USER:-dspace}
POSTGRES_PASSWORD=${POSTGRES_PASSWORD}

BRANDING_DIR=${BRANDING_DIR:-./branding/default}
PRIMARY_COLOR=${PRIMARY_COLOR:-}
SECONDARY_COLOR=${SECONDARY_COLOR:-}

DSPACE_VER=${DSPACE_VER:-dspace-9.3}
DOCKER_OWNER=${DOCKER_OWNER:-dspace}
DOCKER_REGISTRY=${DOCKER_REGISTRY:-docker.io}
COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME}
EOF
chmod 600 .env
check "Institution configuration"

# ── 6. Render config from templates ──────────────────────────────────────
scripts/generate-config.sh
# Reload — generate-config.sh computed and persisted SERVER_IP/REST_URL/etc.
set -a; source .env; set +a

# ── 7. Bring the stack up ─────────────────────────────────────────────────
info "Starting DSpace services (backend can take 3-5 minutes on first boot)..."
docker compose up -d --build
success "Containers started."

wait_healthy() {
  local service="$1" label="$2" max_wait="$3"
  local waited=0 cid status
  while true; do
    cid=$(docker compose ps -q "$service" 2>/dev/null)
    if [[ -n "$cid" ]]; then
      status=$(docker inspect --format '{{.State.Health.Status}}' "$cid" 2>/dev/null || echo "")
      [[ "$status" == "healthy" ]] && break
    fi
    sleep 5
    waited=$((waited + 5))
    if [[ $waited -ge $max_wait ]]; then
      error "$label did not become healthy after ${max_wait}s (last status: ${status:-unknown}). Check: docker compose logs $service"
    fi
  done
  check "$label"
}

wait_healthy postgres "PostgreSQL" 120
wait_healthy solr "Solr" 180
wait_healthy dspace "DSpace 9" 400
check "DSpace Angular"

# ── 8. Administrator ───────────────────────────────────────────────────────
echo ""
echo "============================================================"
echo "  Administrator Account"
echo "============================================================"
scripts/create-admin.sh
check "Administrator"

# ── 9. Starter communities ─────────────────────────────────────────────────
echo ""
info "Seeding starter community structure..."
scripts/setup-communities.sh || warn "Communities script had errors — check manually, or run scripts/setup-communities.sh again."
check "Communities"
check "Branding"

if [[ -n "${DOMAIN:-}" ]]; then
  check "Reverse proxy (Caddyfile rendered — see config/proxy/Caddyfile.template / ./Caddyfile)"
  check "HTTPS (once your reverse proxy is pointed at this install)"
else
  echo "○ Reverse proxy / HTTPS not configured (no DOMAIN set — running in plain IP:port mode)"
fi
check "Health checks"

# ── 10. Summary ─────────────────────────────────────────────────────────
echo ""
echo "============================================================"
echo -e "  ${GREEN}${INSTITUTION_NAME} DSpace 9 repository is READY!${NC}"
echo "============================================================"
echo ""
echo "  Repository : ${UI_URL}"
echo "  REST API   : ${REST_URL}"
echo "  Admin login: ${ADMIN_EMAIL}"
echo ""
echo "  Manage it with:"
echo "    docker compose ps / logs / restart"
echo "    scripts/create-admin.sh          # reset the admin password any time"
echo "    scripts/setup-communities.sh     # re-run against a different CSV"
echo "    ./update.sh                      # pull the latest engine + redeploy"
echo "    ./backup.sh / ./restore.sh       # database + assetstore"
echo "    ./uninstall.sh                   # stop and remove (see --help)"
echo ""
