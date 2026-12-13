# Security and production operations

## Network checklist

The supplied Compose configuration currently publishes:

| Service | Binding | Recommendation |
|---|---|---|
| DSpace REST | `0.0.0.0:<REST_PORT>` | Restrict to reverse proxy / trusted network |
| Angular UI | `0.0.0.0:<UI_PORT>` | Restrict to reverse proxy / trusted network |
| Handle | `127.0.0.1:<HANDLE_PORT>` | Keep loopback unless a specific trusted integration requires otherwise |
| PostgreSQL | Internal Docker network | Do not publish publicly |
| Solr | Internal Docker network | Do not publish publicly |

Do not assume that a reverse proxy automatically protects ports that Docker publishes directly on all host interfaces. Enforce access restrictions with host firewall rules and cloud security groups, or use a production-specific Compose override.

## Secrets and generated files

- Never commit a populated `.env`; it contains the database password and may contain administrator credentials.
- The installer sets restrictive permissions on the generated `.env` file.
- Keep backups encrypted and access-controlled.
- Do not paste credentials into issue reports, screenshots or logs.
- Rotate any secret that has been committed or disclosed.

## Backup and restore

Use `./backup.sh` to create a database and assetstore backup. Use `./restore.sh` only after reviewing the target and confirming that overwriting existing data is intended. Test restore on a separate instance before relying on the procedure for disaster recovery.

## Production release checklist

- [ ] DNS points to the intended host.
- [ ] TLS is active and renewals are monitored.
- [ ] Only intended public ports are open.
- [ ] REST and UI upstream ports are not directly exposed to untrusted networks.
- [ ] `.env` and generated configuration files are protected.
- [ ] PostgreSQL and assetstore backups are scheduled.
- [ ] A restore test has been completed.
- [ ] Administrator credentials are unique and strong.
- [ ] DSpace and container image versions are pinned and upgrade-tested.
