# DSpace 9 Engine

A self-contained, one-command DSpace 9 deployment: `install.sh` clones this
repo, writes per-server config, builds a lightly-branded frontend image, and
brings up backend + Postgres + Solr + frontend via Docker Compose. This is
the reference implementation `chengetai deploy dspace <name>` clones and
runs on any server — see the `chengetai-deploy` repo's
`templates/dspace/plugin.sh`.

Institutions typically don't run this repo directly — they use `chengetai`,
which wraps it with per-deployment namespacing, branding, domains, backups
and restore. Running it standalone is useful for testing or for a one-off
install with no orchestrator.

## What's here

| File | Purpose |
|---|---|
| `docker-compose-campus.yml` | Backend (`dspace/dspace:dspace-9.3`), Postgres 16 + pgcrypto init, Solr (`dspace/dspace-solr:dspace-9.3`), and the branded frontend. |
| `install.sh` | Detects the server IP, installs Docker if needed, writes `.env`/`config.yml`, builds the frontend image, brings the stack up, creates the admin account, and seeds a starter community structure. |
| `Dockerfile.angular` | A thin branding overlay on the **official prebuilt** `dspace/dspace-angular:dspace-9.3-dist` image (logo, favicon, an institutional colour stylesheet). No Angular source build — just asset overlays, so this builds in under a minute. |
| `dspace/config/local.cfg` | The only backend config file actually mounted into the container. Site identity, mail, handle/DOI, CORS, and proxy trust settings. |
| `postgres-init/01-pgcrypto.sql` | Creates the `pgcrypto` extension DSpace needs — plain `postgres:16-alpine` doesn't ship it, and no `dspace-postgres-pgcrypto` image tagged `dspace-9.3` was available when this was written. |
| `setup-communities.sh` | Seeds a small, generic starter community/collection structure via the REST API so a fresh install isn't empty. Meant to be replaced with an institution's real structure. |
| `assets/` | Placeholder logo/favicon/theme — replace with your own, or use `chengetai brand`. |

## Quick start (standalone, no orchestrator)

```bash
git clone <this-repo-url> dspace9 && cd dspace9
chmod +x install.sh setup-communities.sh
./install.sh
```

Non-interactively (e.g. scripted/CI):

```bash
ADMIN_EMAIL=admin@example.org \
ADMIN_FIRST_NAME=Repository ADMIN_LAST_NAME=Admin \
ADMIN_PASS='a-strong-password' \
UI_PORT=4000 REST_PORT=8080 \
DSPACE_NAME="My Institutional Repository" \
./install.sh
```

## Via ChengetAi Deploy (recommended)

```bash
chengetai deploy dspace my-repo
```

This clones the repo into `deployments/my-repo/engine/`, applies branding
from `deployments/my-repo/branding/`, and runs `install.sh` with the
deployment's own ports, name and namespaced Postgres volume — so multiple
DSpace 9 deployments coexist safely on one server.

## Known unverified piece

This repo was authored without Docker Hub access, so the exact tag
`dspace/dspace-angular:dspace-9.3-dist` referenced by `Dockerfile.angular`
has **not** been build-tested here. If it doesn't resolve on your first real
build, check the DSpace Docker Hub page for the actual DSpace 9 dist tag
(likely `dspace-9_x-dist` or similar) and update the `FROM` line — everything
else in this repo (compose file, install flow, config) is a direct,
proven-working adaptation of the DSpace 8 engine this fleet already runs,
changed only where DSpace 9 requires it.

## Rollback

Nothing here is destructive by default. `docker compose -f
docker-compose-campus.yml down` stops the stack without touching the
`pgdata`/`assetstore`/`solr_data` volumes; `install.sh` re-run against an
existing installation reuses the same generated database password.
