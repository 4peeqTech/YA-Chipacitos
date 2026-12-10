-- ============================================================================
-- Gastos G4, correcciones del QA (2026-12-10). Épica Gastos y pagos.
--
-- - Un movimiento anulado se describe igual que cuando estaba vivo (antes decía
--   «Entrada desde…» / «Salida a…»): _movimiento_descripcion lo arma para los dos.
-- - Las funciones nuevas de G4 no se ejecutan sin sesión (anon), como el resto
--   de Gastos; el ayudante _cuenta_con_saldo solo lo llaman las RPC.
-- Down: docs/gastos/down/20261210100000_gastos_cuentas_qa.sql
-- ============================================================================

create or replace function public._movimiento_descripcion(p_tipo text, p_salida boolean, p_otra text, p_motivo text)
returns text
language sql
immutable
as $$
  select case p_tipo
           when 'rendicion_efectivo' then case when p_salida then 'Rendición de efectivo a ' else 'Rendición de efectivo de ' end
           when 'deposito' then case when p_salida then 'Depósito en ' else 'Depósito desde ' end
           when 'extraccion' then case when p_salida then 'Extracción a ' else 'Extracción de ' end
           when 'pago_tarjeta' then case when p_salida then 'Pago de la tarjeta ' else 'Pago de la tarjeta desde ' end
           else case when p_salida then 'Transferencia a ' else 'Transferencia de ' end
         end || p_otra || coalesce(' · ' || nullif(btrim(p_motivo), ''), '');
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


-- Detalle de una cuenta: cada línea con el saldo que queda. Los movimientos y
-- ajustes anulados se ven (sin acumulado) pero no suman.
create or replace function public.cuentas_movimientos(p_cuenta uuid, p_desde date default null, p_hasta date default null)
returns table (
  orden bigint, fecha date, tipo text, documento text, documento_id uuid, descripcion text,
  importe numeric, acumulado numeric, anulado boolean, anulado_motivo text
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
  with vivos as (
    select v.fecha, v.orden_dia, v.creado, v.tipo, v.documento, v.documento_id, v.descripcion, v.importe,
           sum(v.importe) over (order by v.fecha, v.orden_dia, v.creado, v.documento_id rows unbounded preceding) as acumulado,
           false as anulado, null::text as anulado_motivo
    from v_cuentas_movimientos v
    where v.cuenta_id = p_cuenta
  ),
  anulados as (
    select m.fecha, 1 as orden_dia, m.created_at as creado, 'movimiento'::text as tipo, 'movimientos_cuentas'::text as documento,
           m.id as documento_id,
           case when m.cuenta_origen = p_cuenta then _movimiento_descripcion(m.tipo, true, d.nombre, m.motivo)
                else _movimiento_descripcion(m.tipo, false, o.nombre, m.motivo) end as descripcion,
           case when m.cuenta_origen = p_cuenta then -m.importe else m.importe end as importe,
           null::numeric as acumulado, true as anulado, m.anulado_motivo
    from movimientos_cuentas m
    join cajas o on o.id = m.cuenta_origen
    join cajas d on d.id = m.cuenta_destino
    where m.anulado_en is not null and p_cuenta in (m.cuenta_origen, m.cuenta_destino)
    union all
    select a.fecha, 2, a.created_at, 'ajuste', 'ajustes_saldo', a.id, 'Ajuste · ' || a.motivo, a.diferencia,
           null::numeric, true, a.anulado_motivo
    from ajustes_saldo a
    where a.anulado_en is not null and a.cuenta_id = p_cuenta
  ),
  todo as (
    select * from vivos union all select * from anulados
  )
  select row_number() over (order by t.fecha, t.orden_dia, t.creado, t.documento_id),
         t.fecha, t.tipo, t.documento, t.documento_id, t.descripcion, t.importe, t.acumulado, t.anulado, t.anulado_motivo
  from todo t
  where (p_desde is null or t.fecha >= p_desde) and (p_hasta is null or t.fecha <= p_hasta)
  order by 1;
end;
$$;

-- Sin sesión no se ejecuta nada de esto (authenticated conserva su grant).
revoke all on function public.cuentas_saldo(uuid, date) from public, anon;
revoke all on function public.cuentas_resumen() from public, anon;
revoke all on function public.cuentas_movimientos(uuid, date, date) from public, anon;
revoke all on function public.movimientos_registrar(date, uuid, uuid, numeric, text, text) from public, anon;
revoke all on function public.movimientos_anular(uuid, text) from public, anon;
revoke all on function public.cuentas_ajustar_saldo(uuid, date, numeric, text) from public, anon;
revoke all on function public.ajustes_anular(uuid, text) from public, anon;
revoke all on function public.cuentas_guardar(uuid, jsonb) from public, anon;
-- Ayudante: devuelve la fila entera de la cuenta (banco, alias, saldo inicial).
revoke all on function public._cuenta_con_saldo(uuid, date) from public, anon, authenticated;
