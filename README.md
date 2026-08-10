# DSpace 9 Institutional Deployment Kit

A generic, institution-neutral DSpace 9 deployment kit. The same checkout
deploys any institution's repository — nothing in `docker-compose.yml` or
the scripts is hard-coded to a specific college, university or project.
Institution identity, branding, ports and domain all come from `.env` (or
equivalent flags/env vars at install time).

```
dspace9/
├── install.sh              # first-time install (interactive, --flags, or env vars)
├── update.sh                # git pull + regenerate config + redeploy
├── backup.sh / restore.sh   # database + assetstore
├── uninstall.sh              # stop/remove (--purge to also delete data)
│
├── .env.example              # the full institution config contract
├── docker-compose.yml        # generic stack: dspace, postgres, solr, angular
├── Dockerfile.angular        # branding overlay on the official Angular dist image
│
├── config/
│   ├── dspace/local.cfg.template
│   ├── angular/config.prod.yml.template
│   └── proxy/Caddyfile.template
│
├── branding/
│   └── default/               # placeholder logo/favicon/theme.css — replace,
│                               # or point BRANDING_DIR at your own directory
│
├── scripts/
│   ├── generate-config.sh    # renders config/*.template -> dspace-config/, angular-config/
│   ├── create-admin.sh       # create/reset the admin account, standalone
│   └── setup-communities.sh  # seeds communities/collections from a CSV
│
├── data/
│   └── communities.csv        # generic starter community structure
│
└── postgres-init/01-pgcrypto.sql
```

## Quick start

```bash
git clone <this-repo-url> dspace9
cd dspace9
chmod +x install.sh
sudo ./install.sh
```

Prompts for institution name, abbreviation, domain (leave blank to use the
server's IP:port instead of HTTPS/a domain) and admin email, then installs
Docker if needed, brings up the stack, creates the admin account, and seeds
a starter community structure.

### Non-interactive / scripted

```bash
sudo ./install.sh \
  --institution "Belvedere Teachers College" \
  --short-name "BTTC" \
  --domain "repository.belvederettc.ac.zw" \
  --admin-email "admin@belvederettc.ac.zw" \
  --non-interactive
```

Or entirely via environment variables (e.g. from a provisioning script or CI —
pull the password from a secrets store, never commit it):

```bash
INSTITUTION_NAME="Belvedere Teachers College" \
INSTITUTION_SHORT_NAME="BTTC" \
DOMAIN="repository.belvederettc.ac.zw" \
ADMIN_EMAIL="admin@belvederettc.ac.zw" \
ADMIN_PASS="$DSPACE_ADMIN_PASSWORD" \
DSPACE_NAME="Belvedere Teachers College Institutional Repository" \
./install.sh --non-interactive
```

The exact same clone deploys any other institution — nothing here needs
editing or forking, just different `.env` values:

```bash
INSTITUTION_NAME="Nyadire Teachers College" \
INSTITUTION_SHORT_NAME="NTC" \
DOMAIN="repository.nyadire.ac.zw" \
ADMIN_EMAIL="repository@nyadire.ac.zw" \
./install.sh --non-interactive
```

## Domain / HTTPS vs. plain IP:port

Leave `DOMAIN` empty to run in plain IP:port mode — `install.sh` detects
the server's IP and the repository is reachable at `http://<ip>:4000`. Set
`DOMAIN` once a real domain and a reverse proxy are in front of the
install; every URL (backend, frontend, CORS, the rendered `config.yml`)
switches to `https://<domain>` automatically. `config/proxy/Caddyfile.template`
gets rendered to `./Caddyfile` in that case — it isn't wired in
automatically (most fleets already run a shared Caddy in front of several
deployments), but it's a ready-to-use starting point.

## Multiple institutions on one host

Nothing in `docker-compose.yml` sets `container_name:`, and the built
frontend image is tagged `${COMPOSE_PROJECT_NAME}-angular` — both
namespaced per install, computed automatically from the institution's
short name. Two institutions on the same server just need different
`UI_PORT`/`REST_PORT`/`HANDLE_PORT` values (`install.sh` will tell you if
one collides with something already running).

## Branding

```bash
sudo ./install.sh --branding ./my-college-branding
```

Point `BRANDING_DIR` (or `--branding`) at a directory containing
`logo.png`, `favicon.png` and `theme.css` (see `branding/default/` for the
expected files) to replace the placeholder branding — no rebuild required,
it's bind-mounted into the frontend container at runtime. Setting
`PRIMARY_COLOR`/`SECONDARY_COLOR` (hex, e.g. `#003366`) generates a
`theme.css` automatically instead, as long as `BRANDING_DIR` is left at its
default.

`branding/dare-digital-library/` is a ready-made theme (teal `#0e6e8c` /
gold `#d9a62e`, hand-written `theme.css` — not the auto-generated stub) for
Dare Digital Library. Point `.env`'s `BRANDING_DIR` at it and restart the
`angular` service:

```bash
# in .env:
BRANDING_DIR=./branding/dare-digital-library

docker compose up -d angular
```

## Seeding communities

`data/communities.csv` ships a small, generic starter structure (columns:
`community,collection,description` — leave `collection` blank to create a
community with no collections under it yet). Provide your own:

```bash
scripts/setup-communities.sh path/to/your-communities.csv
```

## Day-2 operations

```bash
docker compose ps / logs / restart      # standard compose operations
scripts/create-admin.sh                  # reset the admin password any time, no redeploy
./update.sh                              # git pull the latest engine + redeploy
./backup.sh                              # pg_dump + assetstore tar -> backups/
./restore.sh [backups/backup-...]        # restore a backup (irreversible, confirms first)
./uninstall.sh [--purge]                 # stop + remove (--purge also deletes data)
```

## Real fixes baked into `docker-compose.yml` — do not remove

These were found and fixed against a live install on a busy multi-tenant
server, not theoretical:

- **No fixed Docker subnet.** A pinned `172.x.0.0/16` collided with other
  Docker networks on a host running several unrelated stacks. Docker
  auto-assigns one instead; `proxies.trusted.ipranges` in the rendered
  `local.cfg` lists the whole default auto-assign range (172.17-172.31) to
  cover whatever gets picked.
- **`HANDLE_PORT` is parameterized**, not hardcoded to 8000 — a second
  DSpace install on the same host needs this to differ too, or it fails
  with "port is already allocated" even after changing `UI_PORT`/`REST_PORT`.
- **`dspace` waits for `solr` to report healthy, not just started.**
  Without a real healthcheck on `solr`, `dspace` could start querying it
  before its 6 cores finished being created, crashing on boot instead of
  retrying.
- **`solr` runs its core-creation entrypoint as `user: root`**, then
  `chown -R solr:solr /var/solr` and drops to the unprivileged `solr` user
  via `runuser` before actually starting Solr. A freshly-created named
  volume is root-owned; without this the entrypoint's `precreate-core`/`cp`
  steps silently failed with "Permission denied" for every core, and Solr
  then served its 404 landing page for every query — which looked like a
  dozen different problems before the actual cause was found in its boot
  log.

## Verified vs. not

Verified for real, in a sandbox with no Docker Hub access: `npm`/backend
config generation logic, all shell scripts (`bash -n`), the compose file
(`python3 -c "import yaml; yaml.safe_load(...)"`). The `dspace/dspace-angular:dspace-9.3-dist`
base tag in `Dockerfile.angular` **has** been confirmed to build successfully
on a real server (2026-07-30). The `docker-compose.yml` fixes above were
each root-caused and confirmed fixed against a real, live install — see the
git history for the actual boot logs each fix was based on.
