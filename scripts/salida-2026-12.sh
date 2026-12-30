#!/usr/bin/env bash
# Salida a producción de diciembre 2026: qa entera → main. Instructivo: docs/salida-2026-12/README.md
#
#   scripts/salida-2026-12.sh armar                 → cuenta contra prod qué migraciones de qa faltan y arma los archivos
#   scripts/salida-2026-12.sh ensayar               → migraciones + permisos + apertura de prueba contra prod, termina en ROLLBACK
#   scripts/salida-2026-12.sh aplicar               → (el día) migraciones + permisos, con COMMIT
#   scripts/salida-2026-12.sh conexiones [--aplicar] → claves de Fudo y Posberry de QA a prod (sin --aplicar, ensayo)
#   scripts/salida-2026-12.sh gastos-fudo           → primera sincronización de gastos de Fudo en prod
#   scripts/salida-2026-12.sh config [--aplicar]    → T11: configuración y clasificaciones de QA a prod (sin --aplicar, ensayo)
#   scripts/salida-2026-12.sh apertura AAAA-MM-DD [--ensayo] → liquidación de apertura hasta ese día
#   scripts/salida-2026-12.sh cargas AAAA-MM-DD     → facturas de Fudo (IVA) y ventas de Goya e Ituzaingó desde ese día
#
# Los archivos generados van a $OUT (fuera del repo). Correr desde la raíz del repo, con PATH a ~/.local.
set -euo pipefail
PROD=ahlpthzsjipdpcnjbfdk
OUT="${SALIDA_OUT:-$HOME/Documents/Dev/Trabajo/4peeq/_salidas/ya-2026-12}"
DOC=docs/salida-2026-12
mkdir -p "$OUT"
cd "$(git rev-parse --show-toplevel)"

leer() { local codigo=$1; shift; python3 -I -c "import sys,json;t=sys.stdin.read();d,_=json.JSONDecoder().raw_decode(t[t.index('{'):]);$codigo" "$@"; }
consulta() { supabase db query --remote="$PROD" --read-only "$1" 2>/dev/null; }

# Variables de producción en un archivo temporal (600) que se borra al salir.
ENV_PROD=""
env_prod() {
  [ -n "$ENV_PROD" ] && return
  ENV_PROD=$(mktemp); chmod 600 "$ENV_PROD"; trap 'rm -f "$ENV_PROD"' EXIT
  vercel env pull "$ENV_PROD" --environment=production --yes >/dev/null 2>&1
  grep -q "$PROD" "$ENV_PROD" || { echo "Las variables bajadas no son de producción."; exit 1; }
}
con_prod() {  # corre un comando con la base de producción en el entorno (sin comillas, que los scripts no sacan)
  env_prod
  local u k
  u=$(grep '^NEXT_PUBLIC_SUPABASE_URL=' "$ENV_PROD" | cut -d= -f2- | tr -d '"')
  k=$(grep '^SUPABASE_SERVICE_ROLE_KEY=' "$ENV_PROD" | cut -d= -f2- | tr -d '"')
  NEXT_PUBLIC_SUPABASE_URL="$u" SUPABASE_SERVICE_ROLE_KEY="$k" "$@"
}

armar() {
  consulta "select string_agg(version, ' ' order by version) as v from supabase_migrations.schema_migrations" \
    | leer "print(d['rows'][0]['v'] or '')" | tr ' ' '\n' | sort > "$OUT/prod.txt"
  : > "$OUT/migraciones.txt"
  for f in supabase/migrations/*.sql; do
    v=$(basename "$f" | cut -c1-14)
    grep -qx "$v" "$OUT/prod.txt" || echo "$f" >> "$OUT/migraciones.txt"
  done
  # Lo que no se puede correr dentro de una sola transacción.
  if grep -l -i -E '^\s*(begin|commit|rollback)\s*;|concurrently|alter\s+type\s+\S+\s+add\s+value|\bvacuum\b' $(cat "$OUT/migraciones.txt"); then
    echo "Esas migraciones no van en una sola transacción: revisarlas antes de seguir."; exit 1
  fi
  local migs; migs=$(cat "$OUT/migraciones.txt")
  python3 -I scripts/salida-migraciones.py subir --sin-transaccion $migs > "$OUT/migraciones-sin-tx.sql"
  { echo "-- Salida de diciembre 2026: $(wc -l < "$OUT/migraciones.txt" | tr -d ' ') migraciones + permisos. Generado el $(date '+%d-%m-%Y %H:%M')."
    echo "begin;"; cat "$OUT/migraciones-sin-tx.sql"; echo; echo "-- ===== permisos de la salida ====="; cat "$DOC/permisos.sql"; echo "commit;"; } > "$OUT/salida.sql"
  node scripts/config-qa-a-prod.mjs > "$OUT/config-cuerpo.sql"
  local hasta; hasta=$(date -v-1d +%Y-%m-%d)
  { echo "-- ENSAYO de la salida de diciembre 2026: corre todo y termina en ROLLBACK. Generado el $(date '+%d-%m-%Y %H:%M')."
    # Con la app en uso: si una tabla está ocupada, el ensayo se corta en vez de dejar gente esperando.
    echo "begin;"; echo "set local lock_timeout = '5s';"; echo "create temp table ensayo_inicio on commit drop as select clock_timestamp() as t;"
    # Foto de lo ya cargado, para que verificar.sql diga si algún gasto cambió de importe, forma, estado o pagado.
    echo "create temp table ensayo_antes on commit drop as select g.id, g.monto, g.forma_pago, g.estado, coalesce((select sum(p.monto) from public.gastos_pagos p where p.gasto_id = g.id and p.anulado_en is null), 0) as pagado from public.gastos g;"
    cat "$OUT/migraciones-sin-tx.sql"; echo; echo "-- ===== permisos de la salida ====="; cat "$DOC/permisos.sql"
    echo; echo "-- ===== T11: gastos de Fudo de ejemplo, configuración de QA y un pago de dos facturas ====="
    cat "$DOC/ensayo-fudo.sql"; cat "$OUT/config-cuerpo.sql"; cat "$DOC/ensayo-pago.sql"
    echo; echo "-- ===== apertura de prueba (con el gasto de ejemplo a la fábrica: tiene que dar 1 local) ====="
    sed -e '/^begin;$/d' -e '/^{{FIN}};$/d' -e "s/{{HASTA}}/$hasta/g" "$DOC/apertura.sql" | sed '/^select r ->> /,/^from apertura_resultado;$/d'
    echo "select set_config('request.jwt.claims', '', true);"
    cat "$DOC/verificar.sql"
    echo "rollback;"; } > "$OUT/salida-ensayo.sql"
  echo "$(wc -l < "$OUT/migraciones.txt" | tr -d ' ') migraciones de qa que faltan en prod. Archivos en $OUT:"
  ls -1 "$OUT" | sed 's/^/  /'
}

case "${1:-}" in
  armar) armar ;;
  ensayar)
    armar >/dev/null
    t0=$(date +%s)
    supabase db query --remote="$PROD" --yes -f "$OUT/salida-ensayo.sql" > "$OUT/ensayo-resultado.txt" 2>&1 || true
    echo "Ensayo: $(( $(date +%s) - t0 )) s. Resultado en $OUT/ensayo-resultado.txt"
    grep -o '"message":"[^}]*' "$OUT/ensayo-resultado.txt" && exit 1
    leer "import json as j; f=d['rows'][0]; c=f.pop('config'); [print(f'  {k}: {v}') for k,v in f.items()]; print('  configuración copiada (T11):'); [print('    '+x) for x in (j.loads(c) if isinstance(c,str) else c)]" < "$OUT/ensayo-resultado.txt" ;;
  aplicar)
    [ -s "$OUT/salida.sql" ] || { echo "Falta armar"; exit 1; }
    supabase db query --remote="$PROD" --yes -f "$OUT/salida.sql" ;;
  conexiones)
    env_prod; node scripts/conexiones-qa-a-prod.mjs --prod-env "$ENV_PROD" ${2:-} ;;
  gastos-fudo)
    con_prod npx tsx scripts/gastos-fudo-dev.ts sincronizar --prod ;;
  config)
    fin=rollback; [ "${2:-}" = "--aplicar" ] && fin=commit
    node scripts/config-qa-a-prod.mjs > "$OUT/config-cuerpo.sql"
    { echo "begin;"; cat "$OUT/config-cuerpo.sql"
      echo "select coalesce(json_agg(que || ': ' || detalle order by n), '[]') as cambios from config_cambios;"; echo "$fin;"; } > "$OUT/config-$fin.sql"
    supabase db query --remote="$PROD" --yes -o json -f "$OUT/config-$fin.sql" > "$OUT/config-resultado.txt" 2>&1 || true
    grep -o '"message":"[^}]*' "$OUT/config-resultado.txt" && exit 1
    [ "$fin" = commit ] && echo "Aplicado en producción:" || echo "Ensayo (no quedó nada escrito). Cambiaría:"
    leer "c=d['rows'][0]['cambios']; c=json.loads(c) if isinstance(c,str) else c; print('\n'.join('  '+x for x in c) or '  nada: ya está todo copiado')" < "$OUT/config-resultado.txt" ;;
  apertura)
    hasta="${2:?Falta el día hasta el que está liquidado (AAAA-MM-DD)}"
    fin=commit; [ "${3:-}" = "--ensayo" ] && fin=rollback
    sed -e "s/{{HASTA}}/$hasta/g" -e "s/{{FIN}}/$fin/" "$DOC/apertura.sql" > "$OUT/apertura-$hasta-$fin.sql"
    supabase db query --remote="$PROD" --yes -f "$OUT/apertura-$hasta-$fin.sql" ;;
  cargas)
    desde="${2:?Falta desde qué día (AAAA-MM-DD)}"
    # T8: ventas de los locales con Fudo por día y medio (la proyección promedia los últimos 28 días).
    con_prod npx tsx scripts/fudo-cobros-carga.ts "$desde"
    con_prod npx tsx scripts/fudo-comprobantes-carga.ts "$desde"
    con_prod npx tsx scripts/posberry-locales-carga.ts "$desde" ;;
  *) sed -n '2,13p' "$0" ;;
esac
