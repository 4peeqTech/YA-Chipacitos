-- ============================================================================
-- Gastos G3, ajustes del QA (2026-12-09, tarde): la NC queda «a favor» en todos lados.
--
-- 1. Un gasto con pagos no se pasa a nota de crédito: el pago quedaría adentro de
--    algo que es plata a favor. Trigger en gastos, como el de gastos_pagos.
-- 2. Una NC no vence (v_gastos.vencido) y no cuenta entre los gastos sin pagar
--    (gastos_resumen.pendientes_count y la cantidad de gastos_pendientes_resumen).
--    Los totales en plata la siguen restando.
-- Down: docs/gastos/down/20261209150000_gastos_nc_a_favor.sql
-- ============================================================================

create or replace function public._gastos_no_pasar_a_nc_con_pagos()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.comprobante_tipo = 'NC' and old.comprobante_tipo is distinct from 'NC'
     and exists (select 1 from gastos_pagos p where p.gasto_id = new.id and p.anulado_en is null) then
    raise exception 'Este gasto tiene pagos: anulalos antes de pasarlo a nota de crédito.';
  end if;
  return new;
end;
$$;
drop trigger if exists gastos_no_pasar_a_nc_con_pagos on public.gastos;
create trigger gastos_no_pasar_a_nc_con_pagos before update of comprobante_tipo on public.gastos
  for each row execute function public._gastos_no_pasar_a_nc_con_pagos();

create or replace view public.v_gastos as
select
  g.id, g.fecha, g.local, g.rubro, g.categoria, g.proveedor_id, g.monto, g.forma_pago, g.estado,
  g.observaciones, g.created_at, g.origen, g.fecha_vencimiento,
  g.fudo_id, g.fudo_categoria, g.fudo_proveedor, g.fudo_estado, g.fudo_revisar, g.fudo_sincronizado_en,
  g.recurrente_id, g.periodo, g.a_confirmar,
  pr.nombre as proveedor_nombre,
  pc.nombre as creado_por_nombre,
  f.id as factura_id,
  f.numero as factura_numero,
  ped.numero as factura_pedido_numero,
  coalesce(pg.pagado, 0) as pagado,
  greatest(g.monto - coalesce(pg.pagado, 0), 0) as saldo,
  coalesce(pg.pagos, 0) as pagos,
  coalesce(adj.adjuntos, 0) as adjuntos,
  -- Una NC no vence: es plata a favor, no una deuda.
  (g.estado in ('Pendiente de pago', 'Parcial') and g.fecha_vencimiento < current_date
    and g.comprobante_tipo is distinct from 'NC') as vencido,
  up.fecha as fecha_pago,
  up.caja,
  up.comprobante_url,
  up.forma_pago as ultimo_pago_forma,
  pp.nombre as pagado_por_nombre,
  g.fudo_descripcion,
  g.cuenta,
  cu.nombre as cuenta_nombre,
  cu.uso_gastos,
  g.cuenta_automatica,
  -- G3
  g.comprobante_tipo, g.comprobante_numero, g.comprobante_motivo, g.sin_proveedor_motivo,
  g.neto, g.iva_21, g.iva_10_5, g.iva_27, g.percep_iva, g.percep_iibb, g.otros_impuestos,
  g.anulado_en, g.anulado_motivo, pa.nombre as anulado_por_nombre, g.en_espera,
  case when g.comprobante_tipo = 'NC' then -1 else 1 end as signo,
  coalesce(co.costo, 0) as costo,
  coalesce(rep.reparto, '[]'::jsonb) as reparto,
  coalesce(ven.vencimientos, '[]'::jsonb) as vencimientos
from gastos g
left join plan_cuentas cu on cu.codigo = g.cuenta
left join proveedores pr on pr.id = g.proveedor_id
left join profiles pc on pc.id = g.created_by
left join profiles pa on pa.id = g.anulado_por
left join compras_facturas f on f.gasto_id = g.id
left join compras_pedidos ped on ped.id = f.pedido_id
left join lateral (
  select sum(p.monto) as pagado, count(*) as pagos
  from gastos_pagos p where p.gasto_id = g.id and p.anulado_en is null
) pg on true
left join lateral (
  select p.fecha, p.caja, p.comprobante_url, p.forma_pago, p.registrado_por
  from gastos_pagos p where p.gasto_id = g.id and p.anulado_en is null
  order by p.fecha desc, p.created_at desc limit 1
) up on true
left join profiles pp on pp.id = up.registrado_por
left join lateral (
  select count(*) as adjuntos from gastos_adjuntos a where a.gasto_id = g.id
) adj on true
left join lateral (
  select sum(c.costo) as costo from v_gastos_costo_unidad c where c.gasto_id = g.id
) co on true
left join lateral (
  select jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) order by r.unidad) as reparto
  from gastos_reparto r where r.gasto_id = g.id
) rep on true
left join lateral (
  select jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) order by v.nro) as vencimientos
  from gastos_vencimientos v where v.gasto_id = g.id
) ven on true
where es_admin();

create or replace function public.gastos_resumen(
  p_desde date default null,
  p_hasta date default null,
  p_estado text default 'todos',
  p_local text default null,
  p_q text default null,
  p_origen text default null,
  p_cuenta text default null
)
returns jsonb
language sql
stable
set search_path = public
as $$
  with periodo as (
    select monto, costo, signo, uso_gastos, cuenta, origen from v_gastos
    where estado <> 'Anulado' and (p_desde is null or fecha >= p_desde) and (p_hasta is null or fecha <= p_hasta)
  )
  select jsonb_build_object(
    'pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial')), 0),
    -- Cuántos falta pagar: una NC no se paga (el monto pendiente sí la resta).
    'pendientes_count', (select count(*) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and signo = 1),
    'pagado_periodo', coalesce((
      select sum(p.monto)
      from gastos_pagos p
      join v_gastos g on g.id = p.gasto_id
      where p.anulado_en is null and g.estado <> 'Anulado'
        and (p_desde is null or p.fecha >= p_desde) and (p_hasta is null or p.fecha <= p_hasta)
    ), 0),
    'total_periodo', coalesce((select sum(costo) from periodo where uso_gastos is distinct from 'otro_pago'), 0),
    'gastos_periodo', (select count(*) from periodo where uso_gastos is distinct from 'otro_pago'),
    'otros_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'otro_pago'), 0),
    'otros_count', (select count(*) from periodo where uso_gastos = 'otro_pago'),
    'sin_clasificar_count', (select count(*) from periodo where cuenta is null),
    'filtrado_total', coalesce((select sum(signo * monto) from gastos_listar(p_desde, p_hasta, p_estado, p_local, p_q, p_origen, 'nuevos', p_cuenta) where estado <> 'Anulado'), 0)
  );
$$;

-- Cambia lo que devuelve (suma «filas»): hay que borrarla y crearla de nuevo.
drop function if exists public.gastos_pendientes_resumen(date, date, text, text);
create function public.gastos_pendientes_resumen(
  p_desde date default null,
  p_hasta date default null,
  p_local text default null,
  p_q text default null
)
returns table (local text, cantidad bigint, total numeric, vencidos bigint, filas bigint)
language sql
stable
set search_path = public
as $$
  -- cantidad: los gastos sin pagar (una NC no se paga). filas: todo lo que lista Pendientes, para paginar.
  -- El total sí resta las NC.
  select g.local, count(*) filter (where g.signo = 1), coalesce(sum(g.signo * g.saldo), 0),
         count(*) filter (where g.vencido), count(*)
  from gastos_listar(p_desde, p_hasta, 'pendientes', p_local, p_q, null, 'viejos') g
  group by g.local
  order by g.local;
$$;
revoke execute on function public.gastos_pendientes_resumen(date, date, text, text) from public, anon;
grant execute on function public.gastos_pendientes_resumen(date, date, text, text) to authenticated;
