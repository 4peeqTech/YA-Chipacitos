#!/bin/bash
# Escenarios de R1 (proveedores de Fudo) contra la base de prueba. Todo en una transacción que se descarta.
#   docs/gastos/correr-fudo-proveedores.sh            con la migración del repo (antes de aplicarla)
#   docs/gastos/correr-fudo-proveedores.sh --aplicada con lo que ya está en la base
set -euo pipefail
cd "$(dirname "$0")/../.."
ARCHIVO="$(mktemp -d -t fudo-proveedores)/escenarios.sql"
trap 'rm -rf "$(dirname "$ARCHIVO")"' EXIT
{
  echo 'begin;'
  cat <<'SQL'
create temp table _antes as select
  (select md5(string_agg((to_jsonb(g) - 'proveedor_id')::text, '' order by id)) from gastos g) as gastos,
  (select md5(string_agg(to_jsonb(p)::text, '' order by id)) from pagos p) as pagos,
  (select md5(string_agg(to_jsonb(v)::text, '' order by id)) from gastos_vencimientos v) as venc;
SQL
  if [ "${1:-}" != '--aplicada' ]; then cat supabase/migrations/20261228120000_fudo_proveedores.sql; fi
  cat docs/gastos/escenarios-fudo-proveedores.sql
} > "$ARCHIVO"
npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -o "${SALIDA:-json}" -f "$ARCHIVO"
