-- Vuelve atrás 20261230120000_gastos_recurrentes_vence_dia.sql (R4).
-- Los gastos creados con la forma nueva quedan como están. Los «desde» y «hasta» que la conversión corrió de mes
-- no vuelven solos.
-- Una plantilla guardada con la pantalla nueva que vence el mes siguiente vuelve como «día 31 + N días»: vence igual,
-- salvo que ese mes siguiente sea más corto que N (el 31 de febrero pasaba al 28 y vuelve como 3 de marzo).
-- Se corre junto con volver la pantalla anterior.
CREATE OR REPLACE FUNCTION public.gastos_generar_recurrentes(p_hasta date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hasta  date := coalesce(p_hasta, (now() at time zone 'America/Argentina/Buenos_Aires')::date);
  v_r      gastos_recurrentes%rowtype;
  v_mes    date;
  v_fecha  date;
  v_monto  numeric;
  v_n      int := 0;
begin
  if not (_gastos_puede_sistema() or _gastos_cargar() or _gastos_config()) then
    raise exception 'No tenés permiso para generar los gastos que se repiten.';
  end if;
  -- Dos aperturas a la vez no generan dos veces (además del índice único).
  perform pg_advisory_xact_lock(hashtext('gastos_recurrentes'));

  for v_r in select * from gastos_recurrentes where activo loop
    v_mes := greatest(date_trunc('month', v_r.desde)::date, (date_trunc('month', v_hasta) - interval '11 months')::date);
    while v_mes <= v_hasta loop
      v_fecha := _gastos_dia_del_periodo(v_mes, v_r.dia_del_mes);
      exit when v_fecha > v_hasta or (v_r.hasta is not null and v_fecha > v_r.hasta);
      if v_fecha >= v_r.desde
         and not _periodo_cerrado(to_char(v_mes, 'YYYY-MM'))
         and not exists (select 1 from gastos where recurrente_id = v_r.id and periodo = to_char(v_mes, 'YYYY-MM')) then
        -- Monto variable: el del último que se generó (ya corregido, si lo corrigieron).
        v_monto := v_r.monto;
        if v_r.monto_variable then
          select g.monto into v_monto from gastos g
          where g.recurrente_id = v_r.id order by g.periodo desc limit 1;
          v_monto := coalesce(v_monto, v_r.monto);
        end if;
        insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, observaciones,
                            created_by, origen, recurrente_id, periodo, a_confirmar, fecha_vencimiento)
        values (v_fecha, v_r.local, v_r.cuenta, v_r.proveedor_id, v_monto, v_r.forma_pago,
                'Pendiente de pago', concat_ws(E'\n', v_r.nombre, nullif(btrim(v_r.observaciones), '')),
                v_r.creado_por, 'recurrente', v_r.id, to_char(v_mes, 'YYYY-MM'), v_r.monto_variable,
                case when v_r.dias_para_vencer is not null then v_fecha + v_r.dias_para_vencer end)
        on conflict do nothing;
        if found then v_n := v_n + 1; end if;
      end if;
      v_mes := (v_mes + interval '1 month')::date;
    end loop;
  end loop;
  return jsonb_build_object('generados', v_n);
end;
$function$;

drop function if exists public.gastos_recurrente_guardar(uuid, text, text, text, uuid, numeric, boolean, text, integer, boolean, date, date, text);
CREATE OR REPLACE FUNCTION public.gastos_recurrente_guardar(p_id uuid DEFAULT NULL::uuid, p_nombre text DEFAULT NULL::text, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_monto_variable boolean DEFAULT false, p_forma_pago text DEFAULT NULL::text, p_dia_del_mes integer DEFAULT NULL::integer, p_dias_para_vencer integer DEFAULT NULL::integer, p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_observaciones text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id     uuid;
  v_cuenta text := nullif(btrim(p_cuenta), '');
begin
  if not _gastos_config() then
    raise exception 'No tenés permiso para cargar gastos que se repiten.';
  end if;
  if nullif(btrim(p_nombre), '') is null then
    raise exception 'Poné un nombre, por ejemplo "Alquiler San Lorenzo".';
  end if;
  if not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
    raise exception 'Elegí el local.';
  end if;
  if v_cuenta is null then
    raise exception 'Elegí la cuenta del gasto.';
  end if;
  -- G3: el proveedor es obligatorio (se puede dar de alta rápido desde el formulario).
  if p_proveedor_id is null then
    raise exception 'Elegí el proveedor del gasto que se repite (si no está, dalo de alta).';
  end if;
  -- Al editar, la cuenta que ya tenía se acepta aunque haya dejado de usarse en Gastos.
  if not _gastos_cuenta_valida(v_cuenta)
     and not exists (select 1 from gastos_recurrentes where id = p_id and cuenta = v_cuenta) then
    raise exception 'La cuenta % no se usa en Gastos. Elegí otra.', v_cuenta;
  end if;
  if p_monto is null or p_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a 0.';
  end if;
  if nullif(btrim(p_forma_pago), '') is null then
    raise exception 'Elegí la forma de pago.';
  end if;
  if p_dia_del_mes is null or p_dia_del_mes not between 1 and 31 then
    raise exception 'El día del mes va del 1 al 31.';
  end if;
  if p_dias_para_vencer is not null and p_dias_para_vencer not between 0 and 120 then
    raise exception 'Los días para vencer van de 0 a 120.';
  end if;
  if p_desde is null then
    raise exception 'Elegí desde cuándo se repite.';
  end if;
  if p_hasta is not null and p_hasta < p_desde then
    raise exception 'La fecha de fin no puede ser antes del inicio.';
  end if;

  if p_id is null then
    insert into gastos_recurrentes (nombre, local, cuenta, proveedor_id, monto, monto_variable, forma_pago,
                                    dia_del_mes, dias_para_vencer, desde, hasta, observaciones, creado_por)
    values (btrim(p_nombre), btrim(p_local), v_cuenta, p_proveedor_id, round(p_monto, 2),
            coalesce(p_monto_variable, false), btrim(p_forma_pago), p_dia_del_mes, p_dias_para_vencer, p_desde, p_hasta,
            nullif(btrim(p_observaciones), ''), auth.uid())
    returning id into v_id;
    return v_id;
  end if;

  -- Editar no toca los gastos ya generados: cambia los que vienen.
  update gastos_recurrentes
    set nombre = btrim(p_nombre), local = btrim(p_local), cuenta = v_cuenta,
        proveedor_id = p_proveedor_id, monto = round(p_monto, 2), monto_variable = coalesce(p_monto_variable, false),
        forma_pago = btrim(p_forma_pago), dia_del_mes = p_dia_del_mes, dias_para_vencer = p_dias_para_vencer,
        desde = p_desde, hasta = p_hasta, observaciones = nullif(btrim(p_observaciones), ''), updated_at = now()
    where id = p_id
    returning id into v_id;
  if v_id is null then
    raise exception 'No encontramos ese gasto que se repite. Recargá la página.';
  end if;
  return v_id;
end;
$function$;

revoke all on function public.gastos_recurrente_guardar(uuid, text, text, text, uuid, numeric, boolean, text, integer, integer, date, date, text) from public, anon;
grant execute on function public.gastos_recurrente_guardar(uuid, text, text, text, uuid, numeric, boolean, text, integer, integer, date, date, text) to authenticated;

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

-- La vista anterior. Hay que borrarla y crearla de nuevo: usa las columnas que se van.
drop view if exists public.v_gastos_recurrentes;
create or replace view public.v_gastos_recurrentes as
 SELECT r.id,
    r.nombre,
    r.local,
    r.proveedor_id,
    r.monto,
    r.monto_variable,
    r.forma_pago,
    r.dia_del_mes,
    r.dias_para_vencer,
    r.desde,
    r.hasta,
    r.activo,
    r.observaciones,
    r.creado_por,
    r.created_at,
    r.updated_at,
    r.cuenta,
    pr.nombre AS proveedor_nombre,
    u.periodo AS ultimo_periodo,
    u.monto AS ultimo_monto,
    COALESCE(c.generados, 0::bigint) AS generados,
        CASE
            WHEN r.activo THEN ( SELECT x.f
               FROM ( SELECT _gastos_dia_del_periodo(m.m::date, r.dia_del_mes::integer) AS f
                       FROM generate_series(date_trunc('month'::text, GREATEST(r.desde, (now() AT TIME ZONE 'America/Argentina/Buenos_Aires'::text)::date)::timestamp with time zone), date_trunc('month'::text, GREATEST(r.desde, (now() AT TIME ZONE 'America/Argentina/Buenos_Aires'::text)::date)::timestamp with time zone) + '1 mon'::interval, '1 mon'::interval) m(m)) x
              WHERE x.f >= GREATEST(r.desde, (now() AT TIME ZONE 'America/Argentina/Buenos_Aires'::text)::date) AND NOT (EXISTS ( SELECT 1
                       FROM gastos g
                      WHERE g.recurrente_id = r.id AND g.periodo = to_char(x.f::timestamp with time zone, 'YYYY-MM'::text))) AND (r.hasta IS NULL OR x.f <= r.hasta)
              ORDER BY x.f
             LIMIT 1)
            ELSE NULL::date
        END AS proximo,
    cu.nombre AS cuenta_nombre
   FROM gastos_recurrentes r
     LEFT JOIN plan_cuentas cu ON cu.codigo = r.cuenta
     LEFT JOIN proveedores pr ON pr.id = r.proveedor_id
     LEFT JOIN LATERAL ( SELECT g.periodo,
            g.monto
           FROM gastos g
          WHERE g.recurrente_id = r.id
          ORDER BY g.periodo DESC
         LIMIT 1) u ON true
     LEFT JOIN LATERAL ( SELECT count(*) AS generados
           FROM gastos g
          WHERE g.recurrente_id = r.id) c ON true
  WHERE _gastos_ver();
grant all on public.v_gastos_recurrentes to anon, authenticated, service_role;

alter table public.gastos_recurrentes drop column if exists vence_dia, drop column if exists vence_mes_siguiente;
drop function if exists public._gastos_vence_convertir(date, int, int);
drop function if exists public._gastos_vence_del_periodo(date, int, boolean);
