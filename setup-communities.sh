#!/usr/bin/env bash
# Creates a small, generic starter community/collection structure in DSpace 9.
# Run AFTER the admin account has been created. Institutions typically
# replace this with their own structure via the REST API or the admin UI —
# this just gives a new deployment something to look at immediately.
#
# Usage:
#   chmod +x setup-communities.sh
#   ./setup-communities.sh
#
# Defaults to http://localhost:8080/server (the backend, hit directly — not
# through the frontend's proxy — since that's the reliable path for the CSRF
# handshake below). Override with:
#   DSPACE_URL=http://your-host:8080/server ADMIN_EMAIL=admin@example.org ./setup-communities.sh

set -euo pipefail

DSPACE_URL="${DSPACE_URL:-http://localhost:8080/server}"
ADMIN_EMAIL="${ADMIN_EMAIL:-admin@example.org}"
ADMIN_PASS="${ADMIN_PASS:-changeme}"

COOKIE_JAR=$(mktemp)
trap 'rm -f "$COOKIE_JAR"' EXIT

# ── helpers ──────────────────────────────────────────────────────────────────

get_csrf() {
  # Extract the XSRF token from the response headers. Must be requested
  # directly against the backend (not through a frontend proxy chain) —
  # some proxy configurations don't forward this header reliably.
  curl -s -c "$COOKIE_JAR" -b "$COOKIE_JAR" -D - \
    "${DSPACE_URL}/api/authn/status" -o /dev/null \
    | grep -i "dspace-xsrf-token:" | awk '{print $2}' | tr -d '\r'
}

login() {
  local csrf="$1"
  curl -s -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
    -X POST "${DSPACE_URL}/api/authn/login" \
    -H "X-XSRF-Token: ${csrf}" \
    -d "user=${ADMIN_EMAIL}&password=${ADMIN_PASS}" \
    -D - -o /dev/null | grep -i "authorization:" | awk '{print $2}' | tr -d '\r'
}

create_community() {
  local name="$1" description="$2" csrf="$3" token="$4"
  curl -s -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
    -X POST "${DSPACE_URL}/api/core/communities" \
    -H "Content-Type: application/json" \
    -H "X-XSRF-Token: ${csrf}" \
    -H "Authorization: ${token}" \
    -d "{
      \"name\": \"${name}\",
      \"metadata\": {
        \"dc.title\":       [{\"value\": \"${name}\",        \"language\": \"en_US\"}],
        \"dc.description\": [{\"value\": \"${description}\", \"language\": \"en_US\"}]
      }
    }" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('uuid','ERROR: '+str(d)))"
}

create_collection() {
  local parent_uuid="$1" name="$2" description="$3" csrf="$4" token="$5"
  curl -s -c "$COOKIE_JAR" -b "$COOKIE_JAR" \
    -X POST "${DSPACE_URL}/api/core/collections" \
    -H "Content-Type: application/json" \
    -H "X-XSRF-Token: ${csrf}" \
    -H "Authorization: ${token}" \
    -G --data-urlencode "parent=${parent_uuid}" \
    -d "{
      \"name\": \"${name}\",
      \"metadata\": {
        \"dc.title\":       [{\"value\": \"${name}\",        \"language\": \"en_US\"}],
        \"dc.description\": [{\"value\": \"${description}\", \"language\": \"en_US\"}]
      }
    }" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('uuid','ERROR: '+str(d)))"
}

# ── auth ─────────────────────────────────────────────────────────────────────

echo "Connecting to ${DSPACE_URL} ..."
CSRF=$(get_csrf)
TOKEN=$(login "$CSRF")

if [[ -z "$TOKEN" ]]; then
  echo "ERROR: Login failed. Check ADMIN_EMAIL and ADMIN_PASS."
  exit 1
fi
echo "Logged in as ${ADMIN_EMAIL}"

# Re-fetch CSRF after login (cookie is refreshed)
CSRF=$(grep -i dspace-xsrf-token "$COOKIE_JAR" | awk '{print $NF}')

# ── communities & collections ─────────────────────────────────────────────────

echo ""
echo "Creating starter communities..."

echo -n "  Research Publications ... "
RES=$(create_community "Research Publications" \
  "Peer-reviewed articles, conference papers and reports" "$CSRF" "$TOKEN")
echo "$RES"

echo -n "    Journal Articles ... "
create_collection "$RES" "Journal Articles" \
  "Published journal articles" "$CSRF" "$TOKEN"

echo -n "    Conference Papers ... "
create_collection "$RES" "Conference Papers" \
  "Conference papers and proceedings" "$CSRF" "$TOKEN"

echo -n "  Theses and Dissertations ... "
THESES=$(create_community "Theses and Dissertations" \
  "Student theses, dissertations and final-year projects" "$CSRF" "$TOKEN")
echo "$THESES"

echo -n "  Institutional Repository ... "
INST=$(create_community "Institutional Repository" \
  "Institutional policies, reports and official publications" "$CSRF" "$TOKEN")
echo "$INST"

echo -n "    Policies and Reports ... "
create_collection "$INST" "Policies and Reports" \
  "Official policies, procedures and strategic documents" "$CSRF" "$TOKEN"

echo ""
echo "Done. Replace this starter structure with your own via the admin UI"
echo "or the REST API — this just gives the deployment something to show."
