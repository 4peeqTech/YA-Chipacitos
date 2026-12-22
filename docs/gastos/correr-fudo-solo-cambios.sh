#!/bin/bash
# Compara la sincronización de Fudo de antes con la nueva (T13). Todo en una transacción que se descarta.
#   docs/gastos/correr-fudo-solo-cambios.sh            usa la migración del repo
#   docs/gastos/correr-fudo-solo-cambios.sh --aplicada usa la función que ya está en la base
set -euo pipefail
cd "$(dirname "$0")/../.."
MIGRACION=supabase/migrations/20261222230000_fudo_solo_cambios.sql
ARCHIVO="$(mktemp -t fudo-solo-cambios).sql"
trap 'rm -f "$ARCHIVO" "${ARCHIVO%.sql}"' EXIT
{
  echo 'begin;'
  # La función de antes, con otro nombre, sin el drop del final de la reversión.
  sed -e 's/FUNCTION public.gastos_fudo_aplicar(/FUNCTION public.gastos_fudo_aplicar_vieja(/' -e '/^drop function/d' \
    docs/gastos/down/20261222230000_fudo_solo_cambios.sql
  if [ "${1:-}" != '--aplicada' ]; then cat "$MIGRACION"; fi
  cat docs/gastos/escenarios-fudo-solo-cambios.sql
} > "$ARCHIVO"
npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -o json -f "$ARCHIVO"
