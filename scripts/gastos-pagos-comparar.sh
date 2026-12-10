#!/usr/bin/env bash
# Ensayo de la migración de pagos de G5 (pagos como documento) contra una base, sin aplicarla:
# begin; foto de lo pagado y el estado de cada gasto; migración; foto de nuevo; comparación; rollback.
#
#   scripts/gastos-pagos-comparar.sh fafckqysyvtlslfnpzrh     # dev
#   scripts/gastos-pagos-comparar.sh ahlpthzsjipdpcnjbfdk     # prod (ensayo: termina en rollback)
#
# Tiene que dar diferencias = 0. La migración lleva su propio begin/commit afuera: acá se envuelve en uno solo.
set -euo pipefail
REF="${1:?Pasá el ref del proyecto de Supabase}"
DIR="$(cd "$(dirname "$0")/.." && pwd)"
MIG="$DIR/supabase/migrations/20261210120000_gastos_pagos_documento.sql"
TMP="$(mktemp -t pagos-comparar).sql"
trap 'rm -f "$TMP"' EXIT

{
  echo "begin;"
  cat <<'SQL'
create temp table _nc_con_pagos as
select g.id from gastos g
where g.comprobante_tipo = 'NC' and exists (select 1 from gastos_pagos p where p.gasto_id = g.id and p.anulado_en is null);
create temp table _antes as
select g.id, g.estado, g.monto,
       coalesce(sum(p.monto) filter (where p.anulado_en is null), 0) as pagado,
       count(p.id) filter (where p.anulado_en is null) as pagos
from gastos g left join gastos_pagos p on p.gasto_id = g.id
group by g.id;
SQL
  cat "$MIG"
  cat <<'SQL'
-- El estado se recalcula con las reglas nuevas (si no, se compara el estado guardado consigo mismo).
select gastos_recalcular_estado(id) from gastos where estado <> 'Anulado';
create temp table _despues as
select g.id, g.estado, g.monto,
       coalesce(sum(a.monto) filter (where p.anulado_en is null), 0) as pagado,
       count(a.id) filter (where p.anulado_en is null) as pagos
from gastos g left join gastos_pagos a on a.gasto_id = g.id left join pagos p on p.id = a.pago_id
group by g.id;

select json_build_object(
  'gastos', (select count(*) from _antes),
  'pagos_migrados', (select count(*) from pagos),
  'pagado_antes', (select sum(pagado) from _antes),
  'pagado_despues', (select sum(pagado) from _despues),
  -- Una NC con pagos positivos (de antes del 09-12) cambia de sentido con el modelo nuevo: revisarla a mano.
  'nc_con_pagos', (select count(*) from _nc_con_pagos),
  'diferencias', (select count(*) from _antes a join _despues d using (id)
                  where a.pagado <> d.pagado or a.estado <> d.estado or a.pagos <> d.pagos),
  'ejemplos', (select json_agg(x) from (
      select a.id, a.estado, d.estado as estado_despues, a.pagado, d.pagado as pagado_despues
      from _antes a join _despues d using (id)
      where a.pagado <> d.pagado or a.estado <> d.estado or a.pagos <> d.pagos limit 5) x)
) as comparacion;
SQL
  echo "rollback;"
} > "$TMP"

npx supabase db query --remote="$REF" --yes -f "$TMP" 2>&1 | python3 -c '
import sys, json, re
raw = sys.stdin.read()
m = re.search(r"\{.*\}", raw, re.S)
d = json.loads(m.group(0)) if m else {}
if d.get("rows"):
    print(json.dumps(d["rows"][-1]["comparacion"], ensure_ascii=False, indent=1))
else:
    print(raw[-1500:]); sys.exit(1)
'
