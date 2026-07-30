-- DSpace requires the pgcrypto extension for UUID generation.
-- The official dspace-postgres-pgcrypto image bakes this in; plain
-- postgres:16-alpine does not, so it's created here via
-- docker-entrypoint-initdb.d on first boot (only runs once, against an
-- empty data directory).
CREATE EXTENSION IF NOT EXISTS pgcrypto;
