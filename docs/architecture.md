# DSpace 9 deployment architecture

This document describes the topology implemented by the current `docker-compose.yml` and installer scripts.

## Service topology

```mermaid
flowchart TB
    Client[Repository users] -->|HTTP / HTTPS| Proxy[Reverse proxy / TLS termination]
    Proxy -->|UI upstream| Angular[DSpace Angular UI :4000]
    Proxy -->|REST upstream| DSpace[DSpace backend :8080]
    Angular -->|REST API| DSpace
    DSpace -->|SQL| PG[(PostgreSQL 16)]
    DSpace -->|search / indexing| Solr[(DSpace Solr)]
    DSpace -->|bitstreams| Asset[(Assetstore volume)]
    PG --> PGVol[(Postgres volume)]
    Solr --> SolrVol[(Solr data volume)]
```

## Components

| Component | Responsibility | Persistence |
|---|---|---|
| DSpace backend | REST API, repository business logic and Handle service | Database and assetstore |
| Angular UI | Browser-facing repository interface | Configuration and branding mounted at runtime |
| PostgreSQL | Metadata, users and repository relational data | `pgdata` volume |
| Solr | Search indexes and DSpace discovery services | `solr_data` volume |
| Assetstore | Uploaded bitstreams and original files | `assetstore` volume |
| Installer scripts | Configure, generate runtime config and orchestrate deployment | `.env` and generated config files |

## Installation lifecycle

1. `install.sh` collects institution settings and writes a private `.env` file.
2. `scripts/generate-config.sh` renders DSpace and Angular configuration templates.
3. Docker Compose starts PostgreSQL and Solr and waits for their health checks.
4. The DSpace backend starts after its dependencies report healthy.
5. The Angular UI starts after the backend reports healthy.
6. The installer creates or resets the administrator account and seeds the starter community structure.

The first DSpace startup can take several minutes while the database and application initialise.

## Multiple institutions

The Compose project name and configurable UI, REST and Handle ports allow separate deployments to coexist on one Docker host. Each installation must have its own configuration and persistent volumes. Validate port availability and resource capacity before adding another institution.

## Data and recovery

A complete repository recovery requires, at minimum:

- PostgreSQL database backup;
- DSpace assetstore backup;
- the matching deployment configuration and secrets, stored securely;
- a tested restore procedure.

Solr indexes can generally be rebuilt from repository metadata, but the database and assetstore are essential. Use the supplied `backup.sh` and `restore.sh` scripts and test them on a non-production instance before relying on them.

## Network exposure

The current Compose file binds the DSpace REST port and Angular UI port to `0.0.0.0`; the Handle port is bound to loopback. PostgreSQL and Solr are not published as host ports in the supplied Compose file.

For a public deployment, restrict direct access to the REST and UI host ports to the reverse proxy or trusted network using host firewall rules, cloud security groups or a production Compose override. Publish only the intended HTTPS entry point to the internet. Review the rendered Caddy configuration and verify the final network path from outside the host.
