-- ============================================================================
-- R4 (reunión con Ceci, 23-12-2026): los gastos que se repiten se crean siempre
-- con fecha del día 1 y solo se elige qué día vencen, de ese mes o del siguiente.
--
-- NO SALE EL 29-12. Se aplica junto con la pantalla nueva de «Que se repiten»: la
-- pantalla anterior no puede guardar con esta función, ni la nueva con la anterior.
-- Entre una cosa y la otra solo falla guardar una plantilla, con error y sin escribir.
--
-- Cambian juntas la función que crea los gastos y la que arma la Proyección: si
-- cambia una sola, la Proyección muestra otra fecha que la del gasto creado.
--
-- Las plantillas que ya están se convierten sin mover su próximo vencimiento ni
-- los meses que generan. dia_del_mes y dias_para_vencer quedan en la tabla con el
-- equivalente, solo para la vuelta atrás; se borran en una migración posterior.
-- Los gastos ya creados no se tocan.
-- ============================================================================

alter table public.gastos_recurrentes
  add column if not exists vence_dia smallint,
  add column if not exists vence_mes_siguiente boolean not null default false;

comment on column public.gastos_recurrentes.vence_dia is 'Día en que vence (1 a 31; en un mes más corto, el último día).';
comment on column public.gastos_recurrentes.vence_mes_siguiente is 'true: vence el mes siguiente al del gasto.';
comment on column public.gastos_recurrentes.dia_del_mes is 'En desuso desde R4: el gasto se crea el día 1. Se borra en una migración posterior.';
comment on column public.gastos_recurrentes.dias_para_vencer is 'En desuso desde R4: usar vence_dia y vence_mes_siguiente. Se borra en una migración posterior.';

-- El vencimiento del gasto de un mes. Un día 31 en un mes corto vence el último día.
create or replace function public._gastos_vence_del_periodo(p_mes date, p_dia int, p_mes_siguiente boolean)
returns date
language sql
immutable
set search_path = public
as $$
  select _gastos_dia_del_periodo(
    (date_trunc('month', p_mes) + case when p_mes_siguiente then interval '1 month' else interval '0' end)::date, p_dia);
$$;

-- De «día del mes + días para vencer» a «vence el día», mirando el vencimiento de p_mes.
-- Sin filas si cae más allá del mes siguiente: no se puede escribir de la forma nueva.
create or replace function public._gastos_vence_convertir(p_mes date, p_dia int, p_dias int)
returns table(dia int, siguiente boolean)
language sql
immutable
set search_path = public
as $$
  select case when coalesce(p_dias, 0) = 0 then p_dia else extract(day from v.vence)::int end,
         date_trunc('month', v.vence) > date_trunc('month', p_mes)
  from (select _gastos_dia_del_periodo(p_mes, p_dia) + coalesce(p_dias, 0) as vence) v
  where v.vence < (date_trunc('month', p_mes) + interval '2 months')::date;
$$;

-- La usa v_gastos_recurrentes, y una vista corre sus funciones con los permisos de quien la lee.
revoke all on function public._gastos_vence_del_periodo(date, int, boolean) from public, anon;
grant execute on function public._gastos_vence_del_periodo(date, int, boolean) to authenticated;
revoke all on function public._gastos_vence_convertir(date, int, int) from public, anon, authenticated;

-- ----------------------------------------------------------------------------
-- Convertir las plantillas que ya están.
-- ----------------------------------------------------------------------------
do $$
declare
  v_r      gastos_recurrentes%rowtype;
  v_mes    date;
  v_dia    int;
  v_sig    boolean;
  v_desde  date;
  v_hasta  date;
begin
  for v_r in select * from gastos_recurrentes where vence_dia is null loop
    -- Antes contaba el día: si el de ese mes caía antes de «desde» (o después de «hasta»), ese mes no se creaba.
    v_desde := v_r.desde;
    if _gastos_dia_del_periodo(v_r.desde, v_r.dia_del_mes) < v_r.desde then
      v_desde := (date_trunc('month', v_r.desde) + interval '1 month')::date;
    end if;
    -- El primer mes que falta crear: su vencimiento es el que no se puede mover.
    v_mes := date_trunc('month', greatest(v_desde, _hoy_ar()))::date;
    while exists (select 1 from gastos g where g.recurrente_id = v_r.id and g.periodo = to_char(v_mes, 'YYYY-MM')) loop
      v_mes := (v_mes + interval '1 month')::date;
    end loop;
    select c.dia, c.siguiente into v_dia, v_sig from _gastos_vence_convertir(v_mes, v_r.dia_del_mes, v_r.dias_para_vencer) c;
    if v_dia is null then
      raise exception 'El gasto que se repite «%» vence más allá del mes siguiente (día % + % días). Definí con Administración qué día vence antes de aplicar.',
        v_r.nombre, v_r.dia_del_mes, v_r.dias_para_vencer;
    end if;

    v_hasta := v_r.hasta;
    if v_r.hasta is not null and _gastos_dia_del_periodo(v_r.hasta, v_r.dia_del_mes) > v_r.hasta then
      v_hasta := (date_trunc('month', v_r.hasta) - interval '1 day')::date;
    end if;

    update gastos_recurrentes
      set vence_dia = v_dia, vence_mes_siguiente = v_sig, desde = v_desde,
          -- Si no le quedaba ningún mes por crear, queda pausada en vez de crear uno de más.
          hasta = case when v_hasta < v_desde then v_desde else v_hasta end,
          activo = activo and (v_hasta is null or v_hasta >= v_desde)
      where id = v_r.id;
  end loop;
end $$;

alter table public.gastos_recurrentes
  alter column vence_dia set not null,
  drop constraint if exists gastos_recurrentes_vence_dia_check,
  add constraint gastos_recurrentes_vence_dia_check check (vence_dia between 1 and 31);

-- ----------------------------------------------------------------------------
-- Crear los gastos del mes: fecha = día 1, vencimiento = el día elegido.
-- ----------------------------------------------------------------------------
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
    -- El gasto lleva fecha del día 1: cuenta el mes, no el día de «desde» y «hasta» (uno creado a mitad de mes genera ese mes).
    while v_mes <= v_hasta and (v_r.hasta is null or v_mes <= v_r.hasta) loop
      if not _periodo_cerrado(to_char(v_mes, 'YYYY-MM'))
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
        values (v_mes, v_r.local, v_r.cuenta, v_r.proveedor_id, v_monto, v_r.forma_pago,
                'Pendiente de pago', concat_ws(E'\n', v_r.nombre, nullif(btrim(v_r.observaciones), '')),
                v_r.creado_por, 'recurrente', v_r.id, to_char(v_mes, 'YYYY-MM'), v_r.monto_variable,
                _gastos_vence_del_periodo(v_mes, v_r.vence_dia, v_r.vence_mes_siguiente))
        on conflict do nothing;
        if found then v_n := v_n + 1; end if;
      end if;
      v_mes := (v_mes + interval '1 month')::date;
    end loop;
  end loop;
  return jsonb_build_object('generados', v_n);
end;
$function$;

-- ----------------------------------------------------------------------------
-- Guardar: se elige el día en que vence. Cambia la firma, por eso se borra la anterior.
-- ----------------------------------------------------------------------------
drop function if exists public.gastos_recurrente_guardar(uuid, text, text, text, uuid, numeric, boolean, text, integer, integer, date, date, text);
CREATE OR REPLACE FUNCTION public.gastos_recurrente_guardar(p_id uuid DEFAULT NULL::uuid, p_nombre text DEFAULT NULL::text, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_monto_variable boolean DEFAULT false, p_forma_pago text DEFAULT NULL::text, p_vence_dia integer DEFAULT NULL::integer, p_vence_mes_siguiente boolean DEFAULT false, p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_observaciones text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id     uuid;
  v_cuenta text := nullif(btrim(p_cuenta), '');
  v_sig    boolean := coalesce(p_vence_mes_siguiente, false);
  -- Lo mismo escrito de la forma anterior, solo para la vuelta atrás: «el último día + N» es «el N del mes siguiente».
  v_dia_viejo  int := case when v_sig then 31 else p_vence_dia end;
  v_dias_viejo int := case when v_sig then p_vence_dia else 0 end;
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
  if p_vence_dia is null or p_vence_dia not between 1 and 31 then
    raise exception 'El día en que vence va del 1 al 31.';
  end if;
  if p_desde is null then
    raise exception 'Elegí desde cuándo se repite.';
  end if;
  if p_hasta is not null and p_hasta < p_desde then
    raise exception 'La fecha de fin no puede ser antes del inicio.';
  end if;

  if p_id is null then
    insert into gastos_recurrentes (nombre, local, cuenta, proveedor_id, monto, monto_variable, forma_pago,
                                    dia_del_mes, dias_para_vencer, vence_dia, vence_mes_siguiente, desde, hasta, observaciones, creado_por)
    values (btrim(p_nombre), btrim(p_local), v_cuenta, p_proveedor_id, round(p_monto, 2),
            coalesce(p_monto_variable, false), btrim(p_forma_pago), v_dia_viejo, v_dias_viejo, p_vence_dia, v_sig, p_desde, p_hasta,
            nullif(btrim(p_observaciones), ''), auth.uid())
    returning id into v_id;
    return v_id;
  end if;

  -- Editar no toca los gastos ya generados: cambia los que vienen.
  update gastos_recurrentes
    set nombre = btrim(p_nombre), local = btrim(p_local), cuenta = v_cuenta,
        proveedor_id = p_proveedor_id, monto = round(p_monto, 2), monto_variable = coalesce(p_monto_variable, false),
        forma_pago = btrim(p_forma_pago), dia_del_mes = v_dia_viejo, dias_para_vencer = v_dias_viejo,
        vence_dia = p_vence_dia, vence_mes_siguiente = v_sig,
        desde = p_desde, hasta = p_hasta, observaciones = nullif(btrim(p_observaciones), ''), updated_at = now()
    where id = p_id
    returning id into v_id;
  if v_id is null then
    raise exception 'No encontramos ese gasto que se repite. Recargá la página.';
  end if;
  return v_id;
end;
$function$;

revoke all on function public.gastos_recurrente_guardar(uuid, text, text, text, uuid, numeric, boolean, text, integer, boolean, date, date, text) from public, anon;
grant execute on function public.gastos_recurrente_guardar(uuid, text, text, text, uuid, numeric, boolean, text, integer, boolean, date, date, text) to authenticated;

-- ----------------------------------------------------------------------------
-- Proyección: los que todavía no se crearon, con el mismo vencimiento.
-- ----------------------------------------------------------------------------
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
  -- Gastos que se repiten y todavía no se generaron: el mismo vencimiento con el que se van a crear.
  select 'recurrente', x.vence,
         case when r.monto_variable
              then coalesce((select g.monto from gastos g where g.recurrente_id = r.id order by g.periodo desc limit 1), r.monto)
              else r.monto end,
         r.nombre, coalesce(pr.nombre, 'Sin proveedor') || case when r.monto_variable then ' · monto variable' else '' end,
         r.local, r.id
  from gastos_recurrentes r
  left join proveedores pr on pr.id = r.proveedor_id
  cross join lateral (
    select m::date as mes, _gastos_vence_del_periodo(m::date, r.vence_dia, r.vence_mes_siguiente) as vence, to_char(m, 'YYYY-MM') as periodo
    from generate_series(date_trunc('month', v_hoy), date_trunc('month', p_hasta), interval '1 month') m
  ) x
  where r.activo
    and x.mes >= date_trunc('month', r.desde) and (r.hasta is null or x.mes <= r.hasta)
    and x.vence <= p_hasta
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

-- ----------------------------------------------------------------------------
-- La lista de «Que se repiten»: suma el día en que vence, y «próximo» pasa a ser el
-- vencimiento del primer mes sin crear, el mismo que muestra la Proyección.
-- ----------------------------------------------------------------------------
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
            WHEN r.activo THEN ( SELECT _gastos_vence_del_periodo(m.m::date, r.vence_dia::integer, r.vence_mes_siguiente)
               FROM generate_series(date_trunc('month', GREATEST(r.desde, _hoy_ar())::timestamp),
                                    date_trunc('month', GREATEST(r.desde, _hoy_ar())::timestamp) + interval '2 months', interval '1 month') m(m)
              WHERE NOT (EXISTS ( SELECT 1
                       FROM gastos g
                      WHERE g.recurrente_id = r.id AND g.periodo = to_char(m.m, 'YYYY-MM'))) AND (r.hasta IS NULL OR m.m::date <= r.hasta)
              ORDER BY m.m
             LIMIT 1)
            ELSE NULL::date
        END AS proximo,
    cu.nombre AS cuenta_nombre,
    r.vence_dia,
    r.vence_mes_siguiente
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
