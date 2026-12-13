# DSpace 9 Institutional Deployment Kit

A reusable Docker Compose deployment kit for running institution-branded DSpace 9 repositories. Institution identity, domain, ports and branding are supplied through environment configuration rather than hard-coded into the deployment scripts.

The kit includes an interactive installer, configuration rendering, administrator setup, community/collection seeding, update, backup, restore and uninstall scripts.

> **Project status:** deployment toolkit under active maintenance. The README records validation previously performed by the project author; operators should still test the current checkout, image availability, backups and restore process in a staging environment before production use.

## Architecture

```mermaid
flowchart TB
    Users[Repository users] --> Proxy[Reverse proxy / HTTPS]
    Proxy --> UI[DSpace Angular UI]
    UI --> API[DSpace REST backend]
    API --> DB[(PostgreSQL)]
    API --> Search[(Solr)]
    API --> Files[(Assetstore)]
```

See [architecture documentation](docs/architecture.md) and the [security and operations checklist](docs/security-and-operations.md).

## What is included

- `install.sh` — interactive or non-interactive first-time install and reconfiguration
- `update.sh` — pull and redeploy the latest repository version
- `backup.sh` / `restore.sh` — database and assetstore backup and restore
- `uninstall.sh` — stop and remove the deployment, with an explicit purge option
- `docker-compose.yml` — DSpace, PostgreSQL, Solr and Angular services
- `.env.example` — configuration contract
- `config/` — DSpace, Angular and reverse-proxy templates
- `scripts/` — config generation, admin setup and community seeding
- `branding/default/` — placeholder branding assets

## Requirements

- Linux server with a supported Docker Engine installation
- Docker Compose plugin
- Git, curl and standard shell utilities
- Network access to retrieve required container images
- Adequate CPU, RAM and disk for DSpace, PostgreSQL, Solr and repository bitstreams
- A domain and reverse proxy for a public HTTPS deployment

## Quick start

```bash
git clone https://github.com/wgmasvix-hue/DARE-DSPACE-9-INSTALLATION-PACKAGE.git dspace9
cd dspace9
chmod +x install.sh
sudo ./install.sh
```

The interactive installer requests the institution name, abbreviation, optional domain and administrator email. It generates the deployment configuration, starts the services, waits for health checks, creates the administrator and seeds the starter community structure.

### Non-interactive installation

```bash
sudo ./install.sh \
  --institution "Example University" \
  --short-name "EU" \
  --domain "repository.example.edu" \
  --admin-email "repository-admin@example.edu" \
  --non-interactive
```

For non-interactive use, provide the administrator password securely through the environment or a protected `.env` file. Do not put passwords directly in shell history or source control.

## Configuration

Copy and edit the template if you need to preconfigure values:

```bash
cp .env.example .env
chmod 600 .env
```

The installer writes its generated values to `.env`. Important settings include:

- `INSTITUTION_NAME`, `INSTITUTION_SHORT_NAME`, `DSPACE_NAME`
- `DOMAIN`, `UI_PORT`, `REST_PORT`, `HANDLE_PORT`
- `ADMIN_EMAIL`, `ADMIN_PASS`
- `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`
- `BRANDING_DIR`, `PRIMARY_COLOR`, `SECONDARY_COLOR`
- `DSPACE_VER`, `COMPOSE_PROJECT_NAME`

Never commit a real `.env` file.

## Multiple institutions on one host

The Compose project name namespaces services and volumes. Use a unique project name and non-conflicting UI, REST and Handle ports for every installation. Check host resource capacity and port availability before deploying additional institutions.

## Branding

Supply a branding directory containing the expected logo, favicon and theme assets:

```bash
sudo ./install.sh --branding ./my-institution-branding
```

See `branding/default/` and the relevant configuration templates for the expected filenames and mount points.

## Day-2 operations

```bash
docker compose ps
docker compose logs -f
docker compose restart
./update.sh
./backup.sh
./restore.sh
./uninstall.sh
```

Read the script help and review the target before running destructive operations. In particular, `uninstall.sh --purge` removes persistent data.

## Verification notes

The project documentation records shell syntax checks, Compose YAML parsing and configuration-generation checks previously performed by the author. These checks are not a substitute for a full installation and restore test on the target server. Run the installer in a disposable staging environment before production use.

## Security

The supplied Compose file publishes the DSpace REST and UI ports on all host interfaces. Restrict those ports to the reverse proxy or trusted networks with firewall/security-group rules. PostgreSQL and Solr should remain internal. See [Security and operations](docs/security-and-operations.md).

## License

A `LICENSE` file is not currently present in this repository. The project owner should select and add an explicit open-source license before inviting reuse or external contributions.
