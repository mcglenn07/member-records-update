#!/usr/bin/env bash
# Local test setup: fresh Postgres + PostgREST in Docker, loaded with
# schema.sql, seed.sql and the row level security tests.
# Usage: bash local/start.sh   then   node local/dev-server.mjs
set -euo pipefail
cd "$(dirname "$0")/.."

docker rm -f mru-db mru-rest >/dev/null 2>&1 || true
docker network create mru-net >/dev/null 2>&1 || true

docker run -d --name mru-db --network mru-net -e POSTGRES_PASSWORD=local-only \
  -p 127.0.0.1:54329:5432 postgres:17-alpine >/dev/null
until docker exec mru-db pg_isready -U postgres -h 127.0.0.1 >/dev/null 2>&1; do sleep 1; done

psql() { docker exec -i mru-db psql -U postgres -q -v ON_ERROR_STOP=1 "$@"; }
psql < local/supabase-stub.sql
psql < schema.sql 2>&1 | grep -v NOTICE || true
psql < seed.sql
echo "Row level security tests:"
psql < local/rls-test.sql | grep -v '^$'

docker run -d --name mru-rest --network mru-net -p 127.0.0.1:54330:3000 \
  -e PGRST_DB_URI=postgres://authenticator:local-only@mru-db:5432/postgres \
  -e PGRST_DB_SCHEMAS=public -e PGRST_DB_ANON_ROLE=anon -e PGRST_DB_MAX_ROWS=1000 \
  -e PGRST_JWT_SECRET=local-only-jwt-secret-at-least-32-characters \
  postgrest/postgrest:v12.2.12 >/dev/null
echo "Database ready. Now run: node local/dev-server.mjs"
