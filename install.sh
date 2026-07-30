#!/usr/bin/env bash
# =============================================================================
#  DSpace 9 — Full Installer
#  Works on any Ubuntu/Debian server or PC.
#
#  Usage (one command):
#    curl -fsSL https://raw.githubusercontent.com/wgmasvix-hue/dare-dspace-9-installation-package/main/install.sh | bash
#
#  Or after cloning:
#    chmod +x install.sh && ./install.sh
#
#  Or via ChengetAi Deploy (recommended — handles per-deployment namespacing,
#  branding, domains and backups on top of this installer):
#    chengetai deploy dspace <name>
# =============================================================================
set -euo pipefail

REPO_URL="https://github.com/wgmasvix-hue/dare-dspace-9-installation-package.git"
BRANCH="main"
# Installation directory can be overridden by wrappers (e.g. ChengetAi
# Deploy points this at the deployment's own engine directory).
INSTALL_DIR="${INSTALL_DIR:-$HOME/dspace9}"

# Ports and the instance name are overridable by wrappers/operators;
# the defaults keep existing installations working unchanged.
UI_PORT="${UI_PORT:-4000}"
REST_PORT="${REST_PORT:-8080}"
# The handle-server port — rarely needs changing, but on a host already
# running another DSpace install it must differ too, or the "dspace"
# container fails to start with a "port is already allocated" error even
# after UI_PORT/REST_PORT are set correctly.
HANDLE_PORT="${HANDLE_PORT:-8000}"
DSPACE_NAME="${DSPACE_NAME:-DSpace 9 Institutional Repository}"

# ── Colours ───────────────────────────────────────────────────────────────────
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
info()    { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn()    { echo -e "${YELLOW}[WARN]${NC}  $*"; }
success() { echo -e "${GREEN}[DONE]${NC}  $*"; }
error()   { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

# ── Banner ────────────────────────────────────────────────────────────────────
echo ""
echo "============================================================"
echo "   DSpace 9 Institutional Repository — Automated Installer"
echo "============================================================"
echo ""

# ── 1. Detect LAN/public IP ──────────────────────────────────────────────────
info "Detecting server IP address..."
SERVER_IP=$(ip route get 1.1.1.1 2>/dev/null \
  | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -1)
[[ -z "$SERVER_IP" ]] && SERVER_IP=$(hostname -I | awk '{print $1}')
[[ -z "$SERVER_IP" ]] && error "Cannot detect a server IP. Connect to a network and retry."
success "Server IP: $SERVER_IP"

# ── 2. Install Docker ─────────────────────────────────────────────────────────
if ! command -v docker &>/dev/null; then
  info "Installing Docker..."
  curl -fsSL https://get.docker.com | sudo sh
  sudo usermod -aG docker "$USER"
  success "Docker installed."
else
  success "Docker already installed: $(docker --version)"
fi

# Install Docker Compose plugin if missing
if ! docker compose version &>/dev/null; then
  info "Installing Docker Compose plugin..."
  sudo mkdir -p /usr/local/lib/docker/cli-plugins
  sudo curl -SL https://github.com/docker/compose/releases/download/v2.27.0/docker-compose-linux-x86_64 \
    -o /usr/local/lib/docker/cli-plugins/docker-compose
  sudo chmod +x /usr/local/lib/docker/cli-plugins/docker-compose
  success "Docker Compose installed."
else
  success "Docker Compose: $(docker compose version)"
fi

# ── 3. Clone / update repo ────────────────────────────────────────────────────
if [[ -d "$INSTALL_DIR/.git" ]]; then
  info "Updating existing installation at $INSTALL_DIR..."
  # config.yml is regenerated below every run; docker-compose-campus.yml is
  # fully repo-managed (never hand-edited in place) — discard local edits to
  # both so a manual patch (e.g. a subnet fix) can never block a pull with a
  # merge conflict. (.env is untracked and keeps its secrets.)
  git -C "$INSTALL_DIR" checkout -- config.yml docker-compose-campus.yml 2>/dev/null || true
  git -C "$INSTALL_DIR" fetch origin "$BRANCH"
  git -C "$INSTALL_DIR" checkout "$BRANCH"
  git -C "$INSTALL_DIR" pull origin "$BRANCH"
else
  info "Cloning repository to $INSTALL_DIR..."
  git clone -b "$BRANCH" "$REPO_URL" "$INSTALL_DIR"
fi
cd "$INSTALL_DIR"
success "Repository ready."

# ── 4. Write .env ─────────────────────────────────────────────────────────────
info "Configuring for IP: $SERVER_IP ..."

# The database password is generated once per installation and preserved
# on re-runs. It lives only in this server's .env (never in git).
if [[ -f .env ]] && grep -q '^POSTGRES_PASSWORD=' .env; then
  DB_PASSWORD=$(grep '^POSTGRES_PASSWORD=' .env | head -1 | cut -d= -f2-)
else
  DB_PASSWORD=$(head -c 32 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24)
fi

cat > .env << EOF
SERVER_IP=${SERVER_IP}
POSTGRES_PASSWORD=${DB_PASSWORD}
UI_PORT=${UI_PORT}
REST_PORT=${REST_PORT}
HANDLE_PORT=${HANDLE_PORT}
DSPACE_NAME=${DSPACE_NAME}
EOF
chmod 600 .env

# Write the UI config for the campus stack (plain http on the server IP).
# The compose file's DSPACE_UI_*/DSPACE_REST_* environment variables take
# precedence at runtime; this keeps the mounted file consistent with them.
cat > config.yml << EOF
ui:
  ssl: false
  host: 0.0.0.0
  port: 4000
  namespace: /

rest:
  ssl: false
  host: ${SERVER_IP}
  port: ${REST_PORT}
  namespace: /server
EOF

success "Configuration written."

# ── 5. Build the branded Angular image ────────────────────────────────────────
if ! docker image inspect dspace9-dspace-angular:latest &>/dev/null; then
  info "Building branded Angular image (~2 minutes)..."
  docker build -f Dockerfile.angular -t dspace9-dspace-angular:latest .
  success "Angular image built."
else
  success "Angular image already built."
fi

# ── 6. Start all containers ───────────────────────────────────────────────────
info "Starting DSpace services..."
docker compose -f docker-compose-campus.yml down --remove-orphans 2>/dev/null || true
docker compose -f docker-compose-campus.yml up -d
success "Containers started."

# ── 7. Wait for DSpace backend ────────────────────────────────────────────────
info "Waiting for DSpace backend to start (this takes 3-5 minutes)..."
WAIT=0
until curl -sf "http://localhost:${REST_PORT}/server/api" &>/dev/null; do
  sleep 10
  WAIT=$((WAIT + 10))
  if [[ $WAIT -ge 360 ]]; then
    error "DSpace did not start after 6 minutes. Run: docker logs dspace"
  fi
  echo -n "."
done
echo ""
success "DSpace backend is running!"

# ── 8. Create admin account ───────────────────────────────────────────────────
# Prompts are skipped for any value already provided via environment variables
# (ADMIN_EMAIL, ADMIN_FIRST_NAME, ADMIN_LAST_NAME, ADMIN_PASS), so a wrapper
# like ChengetAi Deploy can run this installer non-interactively.
echo ""
echo "============================================================"
echo "  Create Administrator Account"
echo "============================================================"
echo "  This account will be used to manage the repository."
echo ""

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

  if [[ "$ADMIN_PASS" != "$ADMIN_PASS2" ]]; then
    error "Passwords do not match. Re-run the installer."
  fi
fi

# Check if admin already exists and update password, else create new.
#
# NOTE: create-administrator MUST be run with command-line flags, not by piping
# answers over stdin. DSpace's interactive prompt reads from the terminal via
# System.console(), which is null when stdin is not a TTY (e.g. a here-doc or a
# non-interactive installer), causing:
#   NullPointerException: Cannot invoke "java.io.Console.readLine()" ... console is null
# Passing -e -f -l -c -p makes DSpace skip the console prompt entirely.
if docker exec dspace /dspace/bin/dspace user --list 2>/dev/null | grep -q "$ADMIN_EMAIL"; then
  docker exec dspace /dspace/bin/dspace user --modify \
    --email "$ADMIN_EMAIL" --newPassword "$ADMIN_PASS"
  success "Admin password updated for $ADMIN_EMAIL"
else
  docker exec dspace /dspace/bin/dspace create-administrator \
    -e "$ADMIN_EMAIL" \
    -f "$ADMIN_FIRST_NAME" \
    -l "$ADMIN_LAST_NAME" \
    -c en \
    -p "$ADMIN_PASS"
  success "Admin account created: $ADMIN_EMAIL"
fi

# ── 9. Set up starter communities ─────────────────────────────────────────────
echo ""
info "Setting up starter community structure..."
DSPACE_URL="http://localhost:${REST_PORT}/server" \
  ADMIN_EMAIL="$ADMIN_EMAIL" \
  ADMIN_PASS="$ADMIN_PASS" \
  bash setup-communities.sh || warn "Communities script had errors — check manually."

# ── 10. Final summary ─────────────────────────────────────────────────────────
echo ""
echo "============================================================"
echo -e "  ${GREEN}DSpace 9 is READY!${NC}"
echo "============================================================"
echo ""
echo "  UI (browser):  http://${SERVER_IP}:${UI_PORT}"
echo "  REST API:      http://${SERVER_IP}:${REST_PORT}/server"
echo "  Admin login:   $ADMIN_EMAIL"
echo ""
echo "  Share the UI URL with anyone on the network."
echo ""
echo "  To restart later:  docker compose -f $INSTALL_DIR/docker-compose-campus.yml up -d"
echo "  To stop:           docker compose -f $INSTALL_DIR/docker-compose-campus.yml down"
