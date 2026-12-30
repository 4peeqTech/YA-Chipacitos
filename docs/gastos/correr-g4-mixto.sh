#!/usr/bin/env bash
# Qué pasa con «Mixto» al correr las migraciones pendientes (20261209180000): sin uso, con uso, con el pago
# anulado y con uso solo en un gasto que se repite. Cada caso va en su transacción y termina en ROLLBACK.
#
#   docs/gastos/correr-g4-mixto.sh <url de una base LOCAL con la estructura de producción> <lista de migraciones>
#
# La lista es la que arma `scripts/salida-2026-12.sh armar` (migraciones.txt). Solo acepta una base local.
set -euo pipefail
URL="${1:?Falta la url de la base local}"; LISTA="${2:?Falta la lista de migraciones}"
case "$URL" in *@127.0.0.1:*|*@localhost:*) ;; *) echo "Solo contra una base local."; exit 1 ;; esac
cd "$(dirname "$0")/../.."
PSQL="${PSQL:-psql}"; TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
MIGS=(); while read -r f; do MIGS+=(-f "$f"); done < "$LISTA"
for caso in sin_uso con_uso pago_anulado solo_repite; do
  "$PSQL" "$URL" -X -q -At -v ON_ERROR_STOP=1 -v caso="$caso" -c 'begin' -f docs/gastos/escenarios-g4-mixto-siembra.sql \
    "${MIGS[@]}" -f docs/gastos/escenarios-g4-mixto.sql -c 'rollback' > "$TMP/$caso" 2>&1 || echo "FALLA $caso · se cortó" >> "$TMP/$caso"
  grep -E '^(OK|INFO|FALLA)|ERROR' "$TMP/$caso" || true
done
! grep -qhE '^FALLA|ERROR' "$TMP"/*
