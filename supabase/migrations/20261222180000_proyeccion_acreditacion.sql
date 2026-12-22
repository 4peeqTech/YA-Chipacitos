-- T8 del plan de cierre de Gastos: la proyección de fondos por medio de pago, con los días
-- que tarda cada medio en acreditarse (tarjetas, Mercado Pago). Se cargan en
-- Parámetros › Medios de pago; por defecto 0 (entra el mismo día, como hasta ahora).
-- Reversión: docs/gastos/down/20261222180000_proyeccion_acreditacion.sql

alter table public.cuentas_medios_fudo
  add column if not exists dias_acreditacion smallint not null default 0;
alter table public.cuentas_medios_fudo drop constraint if exists cuentas_medios_fudo_dias_acreditacion_check;
alter table public.cuentas_medios_fudo add constraint cuentas_medios_fudo_dias_acreditacion_check
  check (dias_acreditacion between 0 and 60);

-- Guardar un medio: ahora también sus días de acreditación (null = no se tocan).
drop function if exists public.cuentas_medios_fudo_guardar(uuid, uuid, boolean);
create or replace function public.cuentas_medios_fudo_guardar(p_id uuid, p_cuenta_id uuid, p_no_suma boolean, p_dias_acreditacion integer default null)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_m cuentas_medios_fudo%rowtype;
  v_c cajas%rowtype;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para cambiar los medios de Fudo.';
  end if;
  select * into v_m from cuentas_medios_fudo where id = p_id for update;
  if not found then
    raise exception 'No encontramos ese medio. Recargá la página.';
  end if;
  if p_cuenta_id is not null then
    if coalesce(p_no_suma, false) then
      raise exception 'Un medio que no suma no lleva cuenta.';
    end if;
    select * into v_c from cajas where id = p_cuenta_id;
    if not found then
      raise exception 'No encontramos esa cuenta. Recargá la página.';
    end if;
    if v_c.tipo = 'tarjeta' then
      raise exception 'Lo que se cobra en Fudo no entra a una tarjeta: elegí una caja, un banco o Mercado Pago.';
    end if;
  end if;
  if p_dias_acreditacion is not null and (p_dias_acreditacion < 0 or p_dias_acreditacion > 60) then
    raise exception 'Los días de acreditación van de 0 a 60.';
  end if;
  update cuentas_medios_fudo
  set cuenta_id = p_cuenta_id, no_suma = coalesce(p_no_suma, false) and p_cuenta_id is null,
      dias_acreditacion = coalesce(p_dias_acreditacion, dias_acreditacion), updated_at = now()
  where id = p_id;
end;
$function$;
revoke all on function public.cuentas_medios_fudo_guardar(uuid, uuid, boolean, integer) from public, anon;
grant execute on function public.cuentas_medios_fudo_guardar(uuid, uuid, boolean, integer) to authenticated;

-- Fuentes de la proyección: las ventas por medio, con sus días de acreditación.
CREATE OR REPLACE FUNCTION public.tesoreria_proyeccion_fuentes(p_hasta date)
 RETURNS TABLE(tipo text, fecha date, importe numeric, descripcion text, detalle text, unidad text, ref_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hoy date := _hoy_ar();
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver la proyección de fondos.';
  end if;
  if p_hasta is null or p_hasta < v_hoy or p_hasta > v_hoy + 120 then
    raise exception 'La proyección va de hoy hasta 120 días.';
  end if;

  return query
  -- Saldo de hoy de las cuentas que tienen plata (no las tarjetas, que son deuda).
  select 'saldo'::text, v_hoy, coalesce(s.total, 0), c.nombre, c.tipo, c.unidad, c.id
  from cajas c
  left join lateral (
    select sum(v.importe) as total from v_cuentas_movimientos v where v.cuenta_id = c.id and v.fecha <= v_hoy
  ) s on true
  where coalesce(c.activo, true) and c.tipo <> 'tarjeta'
    and c.saldo_inicial is not null and c.saldo_inicial_fecha <= v_hoy

  union all
  -- Vencimientos de la agenda (lo que falta pagar de cada cuota). Las NC no restan:
  -- la proyección prefiere quedarse corta. Sin fecha de vencimiento, fecha null.
  select 'vencimiento', v.fecha, v.saldo,
         coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'Sin proveedor'),
         nullif(concat_ws(' · ',
           coalesce(cu.nombre, nullif(g.fudo_descripcion, ''), split_part(coalesce(g.observaciones, ''), E'\n', 1)),
           nullif(concat_ws(' ', case g.comprobante_tipo when 'A' then 'Fact. A' when 'B' then 'Fact. B' when 'C' then 'Fact. C'
                                   when 'ticket' then 'Ticket' end, g.comprobante_numero), ''),
           case when fp.tipo = 'debito_automatico' then 'débito automático' end), ''),
         g.local, g.id
  from gastos g
  cross join lateral gastos_vencimientos_saldo(g.id) v
  left join proveedores pr on pr.id = g.proveedor_id
  left join plan_cuentas cu on cu.codigo = g.cuenta
  left join gastos_recurrentes rc on rc.id = g.recurrente_id
  left join formas_pago fp on fp.nombre = coalesce(rc.forma_pago, g.forma_pago)
  where g.estado in ('Pendiente de pago', 'Parcial')
    and g.comprobante_tipo is distinct from 'NC'
    and not g.en_espera
    and v.saldo > 0
    and (v.fecha is null or v.fecha <= p_hasta)
    -- Etapa 0: las compras internas no son deuda con un proveedor (se cancelan con la liquidación).
    -- Tampoco los comprobantes solo para el crédito fiscal (20-12).
    and (cu.uso_gastos is null or cu.uso_gastos not in ('compra_interna', 'solo_iva'))

  union all
  -- Cheques propios entregados que el banco todavía no debitó.
  select 'cheque_propio', ch.fecha_cobro, ch.importe,
         'Cheque N° ' || ch.numero, coalesce(pr.nombre, 'Sin proveedor') || coalesce(' · ' || cc.nombre, ''),
         null::text, ch.id
  from cheques ch
  left join pagos p on p.id = ch.pago_id
  left join proveedores pr on pr.id = p.proveedor_id
  left join cajas cc on cc.id = ch.cuenta_id
  where ch.tipo in ('propio', 'echeq_propio') and ch.estado = 'entregado' and ch.fecha_cobro <= p_hasta

  union all
  -- Cheques de terceros en cartera: entran cuando se pueden cobrar.
  select 'cheque_terceros', ch.fecha_cobro, ch.importe,
         'Cheque N° ' || ch.numero, coalesce(ch.librador, cl.nombre, 'Sin librador'),
         null::text, ch.id
  from cheques ch
  left join cobros co on co.id = ch.cobro_id
  left join clientes cl on cl.id = co.cliente_id
  where ch.tipo in ('terceros', 'echeq_terceros') and ch.estado = 'en_cartera' and ch.fecha_cobro <= p_hasta

  union all
  -- Resúmenes de tarjeta sin pagar: fecha = primer día del mes del resumen; el
  -- vencimiento lo estima la app con el día de cierre (detalle). Deuda anterior: fecha null.
  select 'tarjeta', r.mes, r.importe, r.tarjeta, (select c.dia_cierre::text from cajas c where c.id = r.cuenta_id),
         null::text, r.cuenta_id
  from tarjeta_resumenes() r
  where r.mes is null or r.mes <= p_hasta

  union all
  -- Gastos que se repiten y todavía no se generaron: vencen el día del mes más los días para vencer.
  select 'recurrente', x.fecha + coalesce(r.dias_para_vencer, 0),
         case when r.monto_variable
              then coalesce((select g.monto from gastos g where g.recurrente_id = r.id order by g.periodo desc limit 1), r.monto)
              else r.monto end,
         r.nombre, coalesce(pr.nombre, 'Sin proveedor') || case when r.monto_variable then ' · monto variable' else '' end,
         r.local, r.id
  from gastos_recurrentes r
  left join proveedores pr on pr.id = r.proveedor_id
  cross join lateral (
    select _gastos_dia_del_periodo(m::date, r.dia_del_mes) as fecha, to_char(m, 'YYYY-MM') as periodo
    from generate_series(date_trunc('month', v_hoy), date_trunc('month', p_hasta), interval '1 month') m
  ) x
  where r.activo
    and x.fecha >= r.desde and (r.hasta is null or x.fecha <= r.hasta)
    and x.fecha + coalesce(r.dias_para_vencer, 0) <= p_hasta
    and not exists (select 1 from gastos g where g.recurrente_id = r.id and g.periodo = x.periodo)

  union all
  -- Ventas de los locales de los últimos 28 días (hasta ayer), por local, día y medio, solo
  -- los medios que suman a una cuenta. T8: descripcion = el medio, detalle = sus días de
  -- acreditación. El promedio semanal por medio lo saca la app (lib/tesoreria/proyeccion.ts).
  select 'fudo', f.fecha, sum(f.importe), f.medio, m.dias_acreditacion::text, f.local, null::uuid
  from fudo_cobros_dia f
  join cuentas_medios_fudo m on m.local = f.local and m.medio = f.medio
  where m.cuenta_id is not null and f.fecha between v_hoy - 28 and v_hoy - 1
  group by f.local, f.fecha, f.medio, m.dias_acreditacion

  union all
  -- Lo que deben los clientes con cuenta corriente: sin plazo por cliente, va sin fecha.
  select 'cliente', min(fv.fecha), sum(fv.pendiente), cl.nombre, count(*)::text, null::text, cl.id
  from (
    select f.cliente_id, f.fecha,
           case when f.es_nc then -coalesce(f.saldo_posberry, f.total) else coalesce(f.saldo_posberry, f.total) end
             - coalesce((select sum(a.monto) from cobros_aplicaciones a join cobros co on co.id = a.cobro_id and co.anulado_en is null
                         where a.factura_id = f.id), 0) as pendiente
    from facturas_venta f
    where not f.anulada and not f.contado
  ) fv
  join clientes cl on cl.id = fv.cliente_id
  where fv.pendiente <> 0
  group by cl.id, cl.nombre
  having sum(fv.pendiente) > 0
  order by 1, 2, 7, 6, 3, 4;
end;
$function$;
