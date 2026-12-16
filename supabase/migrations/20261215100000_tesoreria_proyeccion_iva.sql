-- Reunión del 09-12 con Ricardo y Ceci: dos pantallas de consulta, sin tablas nuevas.
--
-- 1. Tesorería › Proyección: «¿me alcanza la plata las próximas semanas?».
--    tesoreria_proyeccion_fuentes(p_hasta) devuelve, sin agrupar, todo lo que
--    entra o sale hasta esa fecha; las semanas y el promedio de Fudo los arma
--    lib/tesoreria/proyeccion.ts (con tests).
-- 2. Gastos › Posición de IVA: IVA de las compras contra IVA de las ventas del
--    mayorista que llegan de Posberry. gastos_posicion_iva(p_mes, p_unidad_mayorista)
--    devuelve los comprobantes del mes; la cuenta la hace lib/gastos/iva.ts.
--
-- Solo lectura. Las dos piden ver Tesorería (como cuentas_resumen); son
-- security definer para que la proyección no dependa de poder pagar (agenda)
-- ni de ver los gastos que se repiten (solo admin por RLS).

-- ---------------------------------------------------------------------------- 1. proyección
create or replace function public.tesoreria_proyeccion_fuentes(p_hasta date)
returns table (
  tipo text, fecha date, importe numeric, descripcion text, detalle text, unidad text, ref_id uuid
)
language plpgsql
stable
security definer
set search_path = public
as $$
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
  -- Ventas de los locales con Fudo de los últimos 28 días (hasta ayer), por local y día,
  -- solo los medios que suman a una cuenta. El promedio semanal lo saca la app.
  select 'fudo', f.fecha, sum(f.importe), f.local, null::text, f.local, null::uuid
  from fudo_cobros_dia f
  join cuentas_medios_fudo m on m.local = f.local and m.medio = f.medio
  where m.cuenta_id is not null and f.fecha between v_hoy - 28 and v_hoy - 1
  group by f.local, f.fecha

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
$$;

-- ---------------------------------------------------------------------------- 2. posición de IVA
create or replace function public.gastos_posicion_iva(p_mes text, p_unidad_mayorista text)
returns table (
  lado text, razon_social_id uuid, razon_social text, condicion_iva text,
  documento_id uuid, fecha date, tipo text, numero text, contraparte text, unidad text,
  neto numeric, iva numeric, percepcion numeric, total numeric
)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver la posición de IVA.';
  end if;
  if p_mes is null or p_mes !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'El mes tiene que ser AAAA-MM.';
  end if;

  return query
  -- Crédito: facturas A y NC de compras imputadas al mes (sin desglose: neto null, la app avisa).
  select 'credito'::text, rs.id, rs.nombre, rs.condicion_iva,
         g.id, g.fecha, g.comprobante_tipo, g.comprobante_numero,
         coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'Sin proveedor'), g.local,
         g.neto, coalesce(g.iva_21, 0) + coalesce(g.iva_10_5, 0) + coalesce(g.iva_27, 0), coalesce(g.percep_iva, 0), g.monto
  from gastos g
  left join locales_config l on l.sucursal = g.local
  left join razones_sociales rs on rs.id = l.razon_social_id
  left join proveedores pr on pr.id = g.proveedor_id
  where g.periodo = p_mes
    and g.comprobante_tipo in ('A', 'NC')
    and g.estado <> 'Anulado' and g.anulado_en is null and not g.en_espera

  union all
  -- Débito: comprobantes de venta de Posberry del mes, de la razón social del mayorista.
  -- Vienen todos (también los «sin factura», PSP/NCP); la app separa los que llevan IVA.
  select 'debito', rs.id, rs.nombre, rs.condicion_iva,
         f.id, f.fecha, f.tipo,
         case when f.numero is null then null
              else coalesce(lpad(f.punto_venta::text, 4, '0') || '-', '') || lpad(f.numero::text, 8, '0') end,
         c.nombre, p_unidad_mayorista,
         f.neto, f.impuestos, 0::numeric, f.total
  from facturas_venta f
  join clientes c on c.id = f.cliente_id
  left join locales_config l on l.sucursal = p_unidad_mayorista
  left join razones_sociales rs on rs.id = l.razon_social_id
  where to_char(f.fecha, 'YYYY-MM') = p_mes and not f.anulada
  order by 1, 6, 5;
end;
$$;

-- Todo en una sola respuesta (QA del 16-12): PostgREST corta las filas en 1000 y la
-- página llamaba a la función dos veces. Un jsonb es un solo valor y no tiene ese tope.
create or replace function public.tesoreria_proyeccion(p_hasta date)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(to_jsonb(f)), '[]'::jsonb) from tesoreria_proyeccion_fuentes(p_hasta) f;
$$;

revoke all on function public.tesoreria_proyeccion(date) from public, anon;
grant execute on function public.tesoreria_proyeccion(date) to authenticated;
revoke all on function public.tesoreria_proyeccion_fuentes(date) from public, anon;
grant execute on function public.tesoreria_proyeccion_fuentes(date) to authenticated;
revoke all on function public.gastos_posicion_iva(text, text) from public, anon;
grant execute on function public.gastos_posicion_iva(text, text) to authenticated;
