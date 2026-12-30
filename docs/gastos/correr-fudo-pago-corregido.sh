#!/bin/bash
# Pagos corregidos en Fudo. Todo en una transacción que se descarta, en la base de prueba.
#   docs/gastos/correr-fudo-pago-corregido.sh            usa las tres migraciones del repo (pago corregido, mes cerrado y espera sin repetir)
#   docs/gastos/correr-fudo-pago-corregido.sh --repite   sin la de espera sin repetir: fallan los «historial» de tres veces lo mismo
#   docs/gastos/correr-fudo-pago-corregido.sh --previa   sin la de mes cerrado: fallan los «gasto cerrado» y los «aviso»
#   docs/gastos/correr-fudo-pago-corregido.sh --antes    con las funciones de antes: los que no son «control» tienen que fallar
#   docs/gastos/correr-fudo-pago-corregido.sh --aplicada usa las funciones que ya están en la base
set -euo pipefail
cd "$(dirname "$0")/../.."
NOMBRE=20261231120000_fudo_pago_corregido.sql
MES=20261231130000_fudo_mes_cerrado.sql
REPITE=20261231140000_fudo_espera_sin_repetir.sql
ARCHIVO="$(mktemp -t fudo-pago-corregido).sql"
trap 'rm -f "$ARCHIVO" "${ARCHIVO%.sql}"' EXIT
{
  echo 'begin;'
  # La comparación de antes, con otro nombre: no pisa la de la base.
  sed -n '/FUNCTION public._gastos_fudo_sin_cambios(/,$p' "docs/gastos/down/$NOMBRE" \
    | sed 's/FUNCTION public._gastos_fudo_sin_cambios(/FUNCTION public._gastos_fudo_sin_cambios_vieja(/'
  case "${1:-}" in
    --antes) cat "docs/gastos/down/$MES" "docs/gastos/down/$NOMBRE" ;;
    --repite) cat "docs/gastos/down/$REPITE" ;;
    --previa) cat "docs/gastos/down/$MES" ;;
    --aplicada) ;;
    *) cat "supabase/migrations/$NOMBRE" "supabase/migrations/$MES" "supabase/migrations/$REPITE" ;;
  esac
  cat docs/gastos/escenarios-fudo-pago-corregido.sql docs/gastos/datos-fudo-pago-corregido.sql
  echo "select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;"
  echo 'rollback;'
} > "$ARCHIVO"
npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -o json -f "$ARCHIVO"
