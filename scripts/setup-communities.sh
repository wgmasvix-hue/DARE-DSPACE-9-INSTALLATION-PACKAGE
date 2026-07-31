#!/usr/bin/env bash
# Seeds communities/collections from a CSV file (community,collection,description
# — see data/communities.csv for the format and a generic starter set).
# Run AFTER the admin account exists (install.sh does this automatically).
#
# Usage:
#   scripts/setup-communities.sh [path/to/communities.csv]
#   (defaults to data/communities.csv)
#
# Env vars: DSPACE_URL (default http://localhost:${REST_PORT:-8080}/server —
# hit the backend directly, not through a frontend proxy chain: that's the
# reliable path for the CSRF handshake below), ADMIN_EMAIL, ADMIN_PASS.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."

[[ -f .env ]] && { set -a; source .env; set +a; }

CSV_FILE="${1:-data/communities.csv}"
[[ -f "$CSV_FILE" ]] || { echo "ERROR: CSV file not found: $CSV_FILE" >&2; exit 1; }

DSPACE_URL="${DSPACE_URL:-http://localhost:${REST_PORT:-8080}/server}"
ADMIN_EMAIL="${ADMIN_EMAIL:-admin@example.org}"
ADMIN_PASS="${ADMIN_PASS:-changeme}"

COOKIE_JAR=$(mktemp)
trap 'rm -f "$COOKIE_JAR"' EXIT

get_csrf() {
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

echo "Connecting to ${DSPACE_URL} ..."
CSRF=$(get_csrf)
TOKEN=$(login "$CSRF")
if [[ -z "$TOKEN" ]]; then
  echo "ERROR: Login failed. Check ADMIN_EMAIL and ADMIN_PASS." >&2
  exit 1
fi
echo "Logged in as ${ADMIN_EMAIL}"
CSRF=$(grep -i dspace-xsrf-token "$COOKIE_JAR" | awk '{print $NF}')

echo ""
echo "Seeding communities/collections from ${CSV_FILE} ..."

# Reads the CSV with Python (handles quoted fields containing commas
# correctly, unlike a naive `IFS=,` split) and prints
# "community\tcollection\tdescription" rows for the bash loop below.
declare -A COMMUNITY_UUID
while IFS=$'\t' read -r community collection description; do
  [[ -z "$community" ]] && continue

  if [[ -z "${COMMUNITY_UUID[$community]:-}" ]]; then
    # Only use this row's description for the community itself if the row
    # has no collection (i.e. it's specifically describing the community).
    community_desc="$community"
    [[ -z "$collection" ]] && community_desc="$description"
    echo -n "  ${community} ... "
    uuid=$(create_community "$community" "$community_desc" "$CSRF" "$TOKEN")
    echo "$uuid"
    COMMUNITY_UUID[$community]="$uuid"
  fi

  if [[ -n "$collection" ]]; then
    echo -n "    ${collection} ... "
    create_collection "${COMMUNITY_UUID[$community]}" "$collection" "$description" "$CSRF" "$TOKEN"
  fi
done < <(python3 -c "
import csv, sys
with open('$CSV_FILE', newline='') as f:
    r = csv.DictReader(f)
    for row in r:
        print('\t'.join([row.get('community','').strip(), row.get('collection','').strip(), row.get('description','').strip()]))
")

echo ""
echo "Done. Add more via the admin UI, the REST API, or your own CSV:"
echo "  scripts/setup-communities.sh path/to/your-communities.csv"
