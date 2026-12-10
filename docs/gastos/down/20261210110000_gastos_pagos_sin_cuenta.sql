-- Down de 20261210110000_gastos_pagos_sin_cuenta: vuelve la vista de 20261210100000
-- (un pago movía su caja salvo cheque, cta. cte. o saldo a favor).
begin;
drop function if exists public.cuentas_pagos_sin_cuenta();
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
    and coalesce(f.tipo, 'efectivo') not in ('cheque_propio', 'echeq_propio', 'cheque_terceros', 'cta_cte', 'saldo_a_favor')

  union all
  select a.cuenta_id, a.fecha, 2, 'ajuste', 'ajustes_saldo', a.id, 'Ajuste · ' || a.motivo, a.diferencia, a.created_at
  from ajustes_saldo a
  where a.anulado_en is null
)
select d.*
from docs d
join cajas c on c.id = d.cuenta_id
where c.saldo_inicial is not null and d.fecha >= c.saldo_inicial_fecha;
drop function if exists public._forma_mueve_cuenta(text, text);
delete from supabase_migrations.schema_migrations where version = '20261210110000';
commit;
