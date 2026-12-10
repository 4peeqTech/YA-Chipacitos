-- ============================================================================
-- Gastos G4 (2026-12-10): un pago mueve su cuenta solo si el tipo coincide con
-- la forma. Épica Gastos y pagos.
--
-- Fudo registra todos los pagos con la caja del local (caja_default), también
-- los de «Tarj. Débito» y «Transferencia»: descontarlos de la caja de efectivo
-- daba un saldo que no existe. Ahora:
-- - efectivo → cuenta de efectivo; transferencia y débito automático → banco,
--   Mercado Pago u otra; tarjeta → tarjeta (lib/gastos/formas.ts, cuentaQuePide).
-- - Una forma sin tipo (no está en formas_pago, ej. «Fudo») no mueve nada.
-- - Lo que no coincide queda «sin cuenta»: cuentas_pagos_sin_cuenta() lo lista
--   para el aviso de Tesorería › Cuentas (Santiago, 10-12, propuesta 1 del QA).
-- Cheque y cta. cte. no mueven a propósito: no son «sin cuenta».
-- Down: docs/gastos/down/20261210110000_gastos_pagos_sin_cuenta.sql
-- ============================================================================

create or replace function public._forma_mueve_cuenta(p_forma_tipo text, p_cuenta_tipo text)
returns boolean
language sql
immutable
as $$
  select coalesce(case p_forma_tipo
    when 'efectivo' then p_cuenta_tipo = 'efectivo'
    when 'transferencia' then p_cuenta_tipo in ('banco', 'mercado_pago', 'otra')
    when 'debito_automatico' then p_cuenta_tipo in ('banco', 'mercado_pago', 'otra')
    when 'tarjeta' then p_cuenta_tipo = 'tarjeta'
    else false
  end, false);
$$;

create or replace view public.v_cuentas_movimientos
with (security_invoker = true) as
with docs as (
  select c.id as cuenta_id, c.saldo_inicial_fecha as fecha, 0 as orden_dia, 'saldo_inicial'::text as tipo,
         'cajas'::text as documento, c.id as documento_id, 'Saldo inicial'::text as descripcion,
         c.saldo_inicial as importe, c.created_at as creado
  from cajas c
  where c.saldo_inicial is not null

  union all
  select m.cuenta_origen, m.fecha, 1, 'movimiento', 'movimientos_cuentas', m.id,
         _movimiento_descripcion(m.tipo, true, d.nombre, m.motivo),
         -m.importe, m.created_at
  from movimientos_cuentas m
  join cajas d on d.id = m.cuenta_destino
  where m.anulado_en is null

  union all
  select m.cuenta_destino, m.fecha, 1, 'movimiento', 'movimientos_cuentas', m.id,
         _movimiento_descripcion(m.tipo, false, o.nombre, m.motivo),
         m.importe, m.created_at
  from movimientos_cuentas m
  join cajas o on o.id = m.cuenta_origen
  where m.anulado_en is null

  union all
  select c.id, p.fecha, 1, 'pago', 'gastos_pagos', p.id,
         'Pago a ' || coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'sin proveedor')
           || coalesce(' · ' || nullif(g.comprobante_numero, ''), '')
           || coalesce(' · ' || p.forma_pago, ''),
         -p.monto, p.created_at
  from gastos_pagos p
  join cajas c on c.nombre = p.caja
  join gastos g on g.id = p.gasto_id
  left join proveedores pr on pr.id = g.proveedor_id
  left join formas_pago f on f.nombre = p.forma_pago
  where p.anulado_en is null
    and _forma_mueve_cuenta(f.tipo, c.tipo)

  union all
  select a.cuenta_id, a.fecha, 2, 'ajuste', 'ajustes_saldo', a.id, 'Ajuste · ' || a.motivo, a.diferencia, a.created_at
  from ajustes_saldo a
  where a.anulado_en is null
)
select d.*
from docs d
join cajas c on c.id = d.cuenta_id
where c.saldo_inicial is not null and d.fecha >= c.saldo_inicial_fecha;

-- Pagos que deberían mover una cuenta y no lo hacen porque la forma no coincide
-- con el tipo de la cuenta. Solo los que contarían (cuenta con saldo inicial y
-- fecha desde él): lo anterior no suma igual.
create or replace function public.cuentas_pagos_sin_cuenta()
returns table (
  pago_id uuid, gasto_id uuid, fecha date, monto numeric, forma_pago text, cuenta text, cuenta_id uuid,
  local text, proveedor text, motivo text
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver los saldos.';
  end if;
  return query
  select p.id, p.gasto_id, p.fecha, p.monto, p.forma_pago, c.nombre, c.id, g.local,
         coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'sin proveedor'),
         case when f.tipo is null then 'La forma «' || coalesce(p.forma_pago, '—') || '» no está en Formas de pago'
              else 'Pago con ' || p.forma_pago || ' en una cuenta de tipo ' || c.tipo end
  from gastos_pagos p
  join cajas c on c.nombre = p.caja
  join gastos g on g.id = p.gasto_id
  left join proveedores pr on pr.id = g.proveedor_id
  left join formas_pago f on f.nombre = p.forma_pago
  where p.anulado_en is null
    and g.anulado_en is null
    and c.saldo_inicial is not null
    and p.fecha >= c.saldo_inicial_fecha
    and coalesce(f.tipo, '') not in ('cheque_propio', 'echeq_propio', 'cheque_terceros', 'cta_cte', 'saldo_a_favor')
    and not _forma_mueve_cuenta(f.tipo, c.tipo)
  order by p.fecha desc, p.created_at desc;
end;
$$;

revoke all on function public.cuentas_pagos_sin_cuenta() from public, anon;
