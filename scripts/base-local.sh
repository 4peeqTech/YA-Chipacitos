#!/usr/bin/env bash
# Base de datos LOCAL y vacía con todas las migraciones del repo, para probar escenarios sin tocar la de prueba.
#   scripts/base-local.sh crear <carpeta>    la arma de cero (unos segundos) en 127.0.0.1:55439, base «ya»
#   scripts/base-local.sh borrar <carpeta>   la apaga y borra la carpeta
# Después: psql postgresql://postgres@127.0.0.1:55439/ya. Necesita initdb/pg_ctl (PG_BIN) y psql (PSQL).
# Con Postgres 16 adapta 20261005180000, que usa «set expression» (Postgres 17). auth, storage y vault son de mentira.
set -euo pipefail
ACCION="${1:?crear o borrar}"; DIR="${2:?Falta la carpeta}"
PG_BIN="${PG_BIN:-$HOME/.local/pgsql/bin}"; PSQL="${PSQL:-$HOME/.local/pgsql17/bin/psql}"
URL=postgresql://postgres@127.0.0.1:55439
cd "$(dirname "$0")/.."
if [ "$ACCION" = borrar ]; then
  [ -f "$DIR/pgdata/PG_VERSION" ] || { echo "Ahí no hay una base local."; exit 1; }
  "$PG_BIN/pg_ctl" -D "$DIR/pgdata" -m fast -w stop || true
  rm -rf "$DIR/pgdata"; exit 0
fi
mkdir -p "$DIR"
if [ ! -d "$DIR/pgdata" ]; then "$PG_BIN/initdb" -D "$DIR/pgdata" -U postgres --locale=C --encoding=UTF8 -A trust > /dev/null; fi
"$PG_BIN/pg_ctl" -D "$DIR/pgdata" status > /dev/null || "$PG_BIN/pg_ctl" -D "$DIR/pgdata" -l "$DIR/pg.log" -w   -o "-p 55439 -c listen_addresses=127.0.0.1 -c unix_socket_directories='' -c fsync=off" start > /dev/null
"$PSQL" $URL/postgres -Xq -v ON_ERROR_STOP=1 -c 'drop database if exists ya' -c 'create database ya'
"$PSQL" $URL/ya -Xq -v ON_ERROR_STOP=1 <<'SQL'
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
  end if;
end $$;
create schema auth; create schema storage; create schema vault; create schema extensions;
create table auth.users(id uuid primary key default gen_random_uuid(), email text, raw_user_meta_data jsonb, raw_app_meta_data jsonb, encrypted_password text, created_at timestamptz default now());
create function auth.uid() returns uuid language sql stable as $$ select (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'sub')::uuid $$;
create function auth.role() returns text language sql stable as $$ select nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role' $$;
create function auth.jwt() returns jsonb language sql stable as $$ select nullif(current_setting('request.jwt.claims',true),'')::jsonb $$;
create table storage.buckets(id text primary key, name text, public boolean default false, file_size_limit bigint, allowed_mime_types text[], created_at timestamptz default now());
create table storage.objects(id uuid primary key default gen_random_uuid(), bucket_id text, name text, owner uuid, owner_id text, metadata jsonb, created_at timestamptz default now());
alter table storage.objects enable row level security;
create function storage.foldername(n text) returns text[] language sql immutable as $$ select string_to_array(n,'/') $$;
create table vault.secrets(id uuid primary key default gen_random_uuid(), name text, secret text, description text);
create view vault.decrypted_secrets as select *, secret decrypted_secret from vault.secrets;
create function vault.create_secret(a text, b text default null, c text default null) returns uuid language sql as $$ insert into vault.secrets(secret,name,description) values(a,b,c) returning id $$;
create function vault.update_secret(i uuid, a text default null, b text default null, c text default null) returns void language sql as $$ update vault.secrets set secret=coalesce(a,secret) where id=i $$;
create publication supabase_realtime;
grant usage on schema public, auth, storage, extensions to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on sequences to anon, authenticated, service_role;
SQL
for f in supabase/migrations/*.sql; do
  case "$f" in
    *20261005180000*) python3 - "$f" <<'PY' ;;
import re, sys
s = open(sys.argv[1]).read()
b = "(case when precio_por = 'base' then cantidad_base else cantidad end) * precio_unitario"
n = f"""alter table compras_factura_items drop column subtotal, drop column iva;
alter table compras_factura_items
  add column subtotal numeric(14,2) generated always as (round({b}, 2)) stored,
  add column iva numeric(14,2) generated always as (round(round({b}, 2) * alicuota_iva / 100, 2)) stored;"""
print(re.sub(r"alter table compras_factura_items\n  alter column subtotal set expression.*?;", lambda m: n, s, flags=re.S))
PY
    *) cat "$f" ;;
  esac | "$PSQL" $URL/ya -Xq -v ON_ERROR_STOP=1 -1 -c 'set client_min_messages = warning' -f - > /dev/null || { echo "Falló $f"; exit 1; }
done
echo "Lista: $(ls supabase/migrations | wc -l | tr -d ' ') migraciones en $URL/ya"
