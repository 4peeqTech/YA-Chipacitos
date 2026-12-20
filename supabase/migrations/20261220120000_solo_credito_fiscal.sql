-- Comprobantes solo para el crédito fiscal (20-12), para la salida de la semana del 28.
--
-- Nico (respuesta 5): la «compra de IVA» no es una compra de mercadería ni de insumos; lo
-- autorizó su contador y quieren tenerla registrada. Santiago (20-12): se cargan sin pago y
-- suman en la posición de IVA, no en la agenda ni como gasto.
--
-- Cuenta nueva 1.4.01.03 con un uso propio, «solo_iva». La factura A se carga como cualquier
-- gasto (con neto e IVA) eligiendo esa cuenta. La posición de IVA ya toma toda factura A o NC
-- no anulada; acá se la saca de la agenda, la proyección, lo pendiente, lo vencido y lo gastado,
-- y no se puede pagar. (La 1.4.01.02 del plan de Nico describe la compra de IVA con plata que
-- sale y vuelve: queda como está, para hablarlo con Nico.)

-- 1. El uso y la cuenta
alter table public.plan_cuentas drop constraint if exists plan_cuentas_uso_gastos_check;
alter table public.plan_cuentas add constraint plan_cuentas_uso_gastos_check
  check (uso_gastos in ('gasto', 'otro_pago', 'compra_interna', 'solo_iva'));
insert into public.plan_cuentas (codigo, nombre, nivel, padre, imputable, tipo, rubro_gasto, categoria_gasto, incluye, uso_gastos, orden, incluye_propuesto)
values ('1.4.01.03', 'Comprobantes solo para crédito fiscal', 4, '1.4.01', true, 'Patrimonial · Activo', 'Cuentas transitorias', 'Partidas pendientes',
        'Facturas A que se registran solo por su IVA (la «compra de IVA», autorizada por el contador): suman en la posición de IVA, pero no son gasto ni se pagan.',
        'solo_iva', 35, false)
on conflict (codigo) do update set uso_gastos = 'solo_iva';

-- 2. Una que no se paga no «vence»
create or replace view public.v_gastos_todos as
SELECT g.id,
    g.fecha,
    g.local,
    g.rubro,
    g.categoria,
    g.proveedor_id,
    g.monto,
    g.forma_pago,
    g.estado,
    g.observaciones,
    g.created_at,
    g.origen,
    g.fecha_vencimiento,
    g.fudo_id,
    g.fudo_categoria,
    g.fudo_proveedor,
    g.fudo_estado,
    g.fudo_revisar,
    g.fudo_sincronizado_en,
    g.recurrente_id,
    g.periodo,
    g.a_confirmar,
    pr.nombre AS proveedor_nombre,
    pc.nombre AS creado_por_nombre,
    f.id AS factura_id,
    f.numero AS factura_numero,
    ped.numero AS factura_pedido_numero,
        CASE
            WHEN g.comprobante_tipo = 'NC'::text THEN '-1'::integer
            ELSE 1
        END::numeric * COALESCE(pg.pagado, 0::numeric) AS pagado,
    GREATEST(g.monto -
        CASE
            WHEN g.comprobante_tipo = 'NC'::text THEN '-1'::integer
            ELSE 1
        END::numeric * COALESCE(pg.pagado, 0::numeric), 0::numeric) AS saldo,
    COALESCE(pg.pagos, 0::bigint) AS pagos,
    COALESCE(adj.adjuntos, 0::bigint) AS adjuntos,
    (g.estado = ANY (ARRAY['Pendiente de pago'::text, 'Parcial'::text])) AND g.fecha_vencimiento < CURRENT_DATE AND g.comprobante_tipo IS DISTINCT FROM 'NC'::text AND (cu.uso_gastos IS NULL OR (cu.uso_gastos <> ALL (ARRAY['compra_interna'::text, 'solo_iva'::text]))) AS vencido,
    up.fecha AS fecha_pago,
    up.caja,
    up.comprobante_url,
    up.forma_pago AS ultimo_pago_forma,
    pp.nombre AS pagado_por_nombre,
    g.fudo_descripcion,
    g.cuenta,
    cu.nombre AS cuenta_nombre,
    cu.uso_gastos,
    g.cuenta_automatica,
    g.comprobante_tipo,
    g.comprobante_numero,
    g.comprobante_motivo,
    g.sin_proveedor_motivo,
    g.neto,
    g.iva_21,
    g.iva_10_5,
    g.iva_27,
    g.percep_iva,
    g.percep_iibb,
    g.otros_impuestos,
    g.anulado_en,
    g.anulado_motivo,
    pa.nombre AS anulado_por_nombre,
    g.en_espera,
        CASE
            WHEN g.comprobante_tipo = 'NC'::text THEN '-1'::integer
            ELSE 1
        END AS signo,
    COALESCE(co.costo, 0::numeric) AS costo,
    COALESCE(rep.reparto, '[]'::jsonb) AS reparto,
    COALESCE(ven.vencimientos, '[]'::jsonb) AS vencimientos,
    g.fudo_espera
   FROM gastos g
     LEFT JOIN plan_cuentas cu ON cu.codigo = g.cuenta
     LEFT JOIN proveedores pr ON pr.id = g.proveedor_id
     LEFT JOIN profiles pc ON pc.id = g.created_by
     LEFT JOIN profiles pa ON pa.id = g.anulado_por
     LEFT JOIN compras_facturas f ON f.gasto_id = g.id
     LEFT JOIN compras_pedidos ped ON ped.id = f.pedido_id
     LEFT JOIN LATERAL ( SELECT sum(a.monto) AS pagado,
            count(*) AS pagos
           FROM gastos_pagos a
             JOIN pagos p ON p.id = a.pago_id
          WHERE a.gasto_id = g.id AND p.anulado_en IS NULL) pg ON true
     LEFT JOIN LATERAL ( SELECT p.fecha,
            c.nombre AS caja,
            p.comprobante_url,
            p.forma_pago,
            p.registrado_por
           FROM gastos_pagos a
             JOIN pagos p ON p.id = a.pago_id
             LEFT JOIN cajas c ON c.id = p.cuenta_id
          WHERE a.gasto_id = g.id AND p.anulado_en IS NULL
          ORDER BY p.fecha DESC, p.created_at DESC
         LIMIT 1) up ON true
     LEFT JOIN profiles pp ON pp.id = up.registrado_por
     LEFT JOIN LATERAL ( SELECT count(*) AS adjuntos
           FROM gastos_adjuntos a
          WHERE a.gasto_id = g.id) adj ON true
     LEFT JOIN LATERAL ( SELECT sum(c.costo) AS costo
           FROM v_gastos_costo_unidad c
          WHERE c.gasto_id = g.id) co ON true
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) ORDER BY r.unidad) AS reparto
           FROM gastos_reparto r
          WHERE r.gasto_id = g.id) rep ON true
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) ORDER BY v.nro) AS vencimientos
           FROM gastos_vencimientos v
          WHERE v.gasto_id = g.id) ven ON true
  WHERE _gastos_ver();

-- 3. Agenda y proyección
CREATE OR REPLACE FUNCTION public.gastos_agenda()
 RETURNS TABLE(gasto_id uuid, nro integer, vence date, importe numeric, saldo_gasto numeric, es_nc boolean, vencido boolean, fecha date, local text, proveedor_id uuid, proveedor text, titulo text, comprobante text, forma_pago text, origen text, estado text, debito_cuenta_id uuid, debito_cuenta text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hoy date := _hoy_ar();
begin
  if not _puede_pagar() then
    raise exception 'No tenés permiso para ver la agenda de pagos.';
  end if;
  return query
  select g.id, v.nro, v.fecha, (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * v.saldo,
         (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * (g.monto - _gasto_pagado(g.id)),
         coalesce(g.comprobante_tipo = 'NC', false),
         g.comprobante_tipo is distinct from 'NC' and v.fecha < v_hoy,
         g.fecha, g.local, g.proveedor_id,
         coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'Sin proveedor'),
         coalesce(cu.nombre, nullif(g.fudo_descripcion, ''), g.observaciones, g.categoria),
         nullif(concat_ws(' ', case g.comprobante_tipo when 'NC' then 'NC' when 'A' then 'Fact. A' when 'B' then 'Fact. B'
                                     when 'C' then 'Fact. C' when 'ticket' then 'Ticket' end, g.comprobante_numero), ''),
         g.forma_pago, g.origen, g.estado,
         case when fp.tipo = 'debito_automatico' then rc.cuenta_debito_id end,
         case when fp.tipo = 'debito_automatico' then cd.nombre end
  from gastos g
  cross join lateral gastos_vencimientos_saldo(g.id) v
  left join proveedores pr on pr.id = g.proveedor_id
  left join plan_cuentas cu on cu.codigo = g.cuenta
  left join gastos_recurrentes rc on rc.id = g.recurrente_id
  -- El débito sale de la forma del gasto que se repite (el gasto del mes pudo generarse antes de cambiarla).
  left join formas_pago fp on fp.nombre = coalesce(rc.forma_pago, g.forma_pago)
  left join cajas cd on cd.id = rc.cuenta_debito_id
  where g.estado in ('Pendiente de pago', 'Parcial') and v.saldo > 0 and not g.en_espera
    -- Etapa 0: lo que un local le compra a la fábrica se paga con la liquidación, no desde la agenda.
    -- Tampoco los comprobantes solo para el crédito fiscal: no se pagan (20-12).
    and (cu.uso_gastos is null or cu.uso_gastos not in ('compra_interna', 'solo_iva'))
  order by v.fecha, g.fecha, g.id, v.nro;
end;
$function$;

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
$function$;

-- 4. Resumen de Gastos: fuera de lo pendiente; aparte, cuántos hay
CREATE OR REPLACE FUNCTION public.gastos_resumen(p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_estado text DEFAULT 'todos'::text, p_local text DEFAULT NULL::text, p_q text DEFAULT NULL::text, p_origen text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with periodo as (
    select monto, costo, signo, uso_gastos, cuenta, origen from v_gastos
    where estado <> 'Anulado'
      and (p_desde is null or coalesce(periodo, to_char(fecha::timestamp, 'YYYY-MM')) >= to_char(p_desde, 'YYYY-MM'))
      and (p_hasta is null or coalesce(periodo, to_char(fecha::timestamp, 'YYYY-MM')) <= to_char(p_hasta, 'YYYY-MM'))
  )
  select jsonb_build_object(
    'espera_count', (select count(*) from v_gastos_todos where en_espera and estado <> 'Anulado'),
    'cambios_espera_count', (select count(*) from v_gastos_todos where not en_espera and fudo_espera is not null),
    -- Etapa 0: lo pendiente es lo que se le debe a un proveedor; las compras internas van aparte.
    'pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and (uso_gastos is null or uso_gastos not in ('compra_interna', 'solo_iva'))), 0),
    -- Cuántos falta pagar: una NC no se paga (el monto pendiente sí la resta).
    'pendientes_count', (select count(*) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and signo = 1 and (uso_gastos is null or uso_gastos not in ('compra_interna', 'solo_iva'))),
    'internas_pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and uso_gastos = 'compra_interna'), 0),
    'pagado_periodo', coalesce((
      select sum(a.monto)
      from gastos_pagos a
      join pagos p on p.id = a.pago_id
      join v_gastos g on g.id = a.gasto_id
      where p.anulado_en is null and g.estado <> 'Anulado'
        -- La liquidación de compras internas no es plata que sale: la plata se movió entre cuentas.
        and g.uso_gastos is distinct from 'compra_interna'
        and (p_desde is null or p.fecha >= p_desde) and (p_hasta is null or p.fecha <= p_hasta)
    ), 0),
    'total_periodo', coalesce((select sum(costo) from periodo where uso_gastos is null or uso_gastos = 'gasto'), 0),
    'gastos_periodo', (select count(*) from periodo where uso_gastos is null or uso_gastos = 'gasto'),
    'internas_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'compra_interna'), 0),
    'internas_count', (select count(*) from periodo where uso_gastos = 'compra_interna'),
    -- Comprobantes solo para el crédito fiscal (20-12): no son gasto ni deuda; suman en la posición de IVA.
    'credito_fiscal_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'solo_iva'), 0),
    'credito_fiscal_count', (select count(*) from periodo where uso_gastos = 'solo_iva'),
    'otros_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'otro_pago'), 0),
    'otros_count', (select count(*) from periodo where uso_gastos = 'otro_pago'),
    'sin_clasificar_count', (select count(*) from periodo where cuenta is null),
    'filtrado_total', coalesce((select sum(signo * monto) from gastos_listar(p_desde, p_hasta, p_estado, p_local, p_q, p_origen, 'nuevos', p_cuenta) where estado <> 'Anulado'), 0)
  );
$function$;

-- 5. Lista: fuera de «Pendientes de pago»; filtro de cuenta «credito_fiscal»
CREATE OR REPLACE FUNCTION public.gastos_listar(p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_estado text DEFAULT 'todos'::text, p_local text DEFAULT NULL::text, p_q text DEFAULT NULL::text, p_origen text DEFAULT NULL::text, p_orden text DEFAULT 'nuevos'::text, p_cuenta text DEFAULT NULL::text)
 RETURNS SETOF v_gastos
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select v.*
  from v_gastos_todos v
  where case when p_estado = 'espera' then (v.en_espera and v.estado <> 'Anulado') or v.fudo_espera is not null
             else not v.en_espera end
    and (p_estado = 'espera' or p_desde is null or coalesce(v.periodo, to_char(v.fecha::timestamp, 'YYYY-MM')) >= to_char(p_desde, 'YYYY-MM'))
    and (p_estado = 'espera' or p_hasta is null or coalesce(v.periodo, to_char(v.fecha::timestamp, 'YYYY-MM')) <= to_char(p_hasta, 'YYYY-MM'))
    and case coalesce(p_estado, 'todos')
          when 'pendientes' then v.estado in ('Pendiente de pago', 'Parcial') and (v.uso_gastos is null or v.uso_gastos not in ('compra_interna', 'solo_iva'))
          when 'pagados' then v.estado = 'Pagado'
          when 'anulados' then v.estado = 'Anulado'
          else true
        end
    and (nullif(btrim(p_local), '') is null or v.local = btrim(p_local)
         or exists (select 1 from jsonb_array_elements(v.reparto) r where r->>'unidad' = btrim(p_local)))
    and (nullif(btrim(p_origen), '') is null or v.origen = btrim(p_origen))
    and case coalesce(nullif(btrim(p_cuenta), ''), '')
          when '' then true
          when 'sin' then v.cuenta is null
          when 'otros' then v.uso_gastos = 'otro_pago'
          when 'internas' then v.uso_gastos = 'compra_interna'
          when 'credito_fiscal' then v.uso_gastos = 'solo_iva'
          else v.cuenta = btrim(p_cuenta) or v.cuenta like btrim(p_cuenta) || '.%'
        end
    and (
      nullif(btrim(p_q), '') is null
      or strpos(
        _gastos_norm(concat_ws(' ', v.proveedor_nombre, v.cuenta_nombre, v.categoria, v.rubro, v.local, v.observaciones,
                               v.factura_numero, v.fudo_descripcion, v.fudo_categoria, v.fudo_proveedor,
                               v.comprobante_numero, regexp_replace(coalesce(v.comprobante_numero, ''), '\D', '', 'g'),
                               case when v.factura_pedido_numero is not null
                                    then 'P-' || lpad(v.factura_pedido_numero::text, 4, '0') end)),
        _gastos_norm(btrim(p_q))
      ) > 0
    )
  order by
    case when p_orden = 'viejos' then v.fecha end asc,
    case when p_orden is distinct from 'viejos' then v.fecha end desc,
    v.created_at desc,
    v.id desc;
$function$;

-- 6. No se pagan
CREATE OR REPLACE FUNCTION public.pagos_registrar(p_pago jsonb, p_aplicaciones jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_fecha    date := nullif(p_pago->>'fecha', '')::date;
  v_forma    formas_pago%rowtype;
  v_cuenta   cajas%rowtype;
  v_importe  numeric := round(coalesce(nullif(p_pago->>'importe', '')::numeric, 0), 2);
  v_afavor   numeric := round(coalesce(nullif(p_pago->>'usar_a_favor', '')::numeric, 0), 2);
  v_cheques  jsonb := coalesce(p_pago->'cheques', '[]'::jsonb);
  v_ch_ids   uuid[];
  v_propio   boolean;
  v_terceros boolean;
  v_ids      uuid[];
  v_prov     uuid;
  v_n        int;
  v_auto     boolean;
  v_disp     numeric;
  v_falta    numeric := 0;
  v_suma     numeric := 0;
  v_positivo boolean := false;
  v_saldo_f  numeric;
  v_id       uuid;
  v_todo_favor boolean := false;
  v_neto     numeric;
  v_txt      text;
  v_cuotas   int;
  v_cuota    numeric;
  v_mes1     date;
  r          record;
begin
  if not _puede_pagar() then
    raise exception 'No tenés permiso para registrar pagos.';
  end if;
  if v_fecha is null then
    raise exception 'Elegí la fecha del pago.';
  end if;
  select * into v_forma from formas_pago where nombre = btrim(p_pago->>'forma');
  if not found then
    raise exception 'Elegí la forma de pago.';
  end if;
  if v_forma.tipo = 'cta_cte' then
    raise exception 'Cuenta corriente no es una forma de pago: el gasto queda pendiente hasta que se pague.';
  end if;
  v_propio := v_forma.tipo in ('cheque_propio', 'echeq_propio');
  v_terceros := v_forma.tipo = 'cheque_terceros';
  -- G8: con tarjeta, las cuotas (por defecto una).
  v_cuotas := nullif(p_pago->>'cuotas', '')::int;
  if v_cuotas is not null and v_forma.tipo <> 'tarjeta' and v_cuotas <> 1 then
    raise exception 'Las cuotas son solo para pagos con tarjeta.';
  end if;

  select array_agg(distinct (x->>'gasto_id')::uuid) into v_ids from jsonb_array_elements(coalesce(p_aplicaciones, '[]'::jsonb)) x;
  if v_ids is null or cardinality(v_ids) = 0 then
    raise exception 'Elegí al menos un gasto para pagar.';
  end if;
  if (select count(*) from jsonb_array_elements(p_aplicaciones)) <> cardinality(v_ids) then
    raise exception 'Un gasto aparece dos veces en el pago: dejalo una sola vez.';
  end if;
  -- En orden de id, para que dos pagos de los mismos gastos no se traben.
  perform 1 from gastos where id = any(v_ids) order by id for update;
  select count(*), min(proveedor_id::text)::uuid into v_n, v_prov from gastos where id = any(v_ids);
  if v_n <> cardinality(v_ids) then
    raise exception 'No encontramos alguno de los gastos. Recargá la página.';
  end if;
  if cardinality(v_ids) > 1 and (exists (select 1 from gastos where id = any(v_ids) and proveedor_id is null)
                                 or (select count(distinct proveedor_id) from gastos where id = any(v_ids)) > 1) then
    raise exception 'Todos los gastos de un pago tienen que ser del mismo proveedor.';
  end if;
  if exists (select 1 from gastos where id = any(v_ids) and estado = 'Anulado') then
    raise exception 'Uno de los gastos está anulado: no se paga.';
  end if;
  -- 20-12: un comprobante solo para el crédito fiscal no se paga.
  if exists (select 1 from gastos g join plan_cuentas cu on cu.codigo = g.cuenta where g.id = any(v_ids) and cu.uso_gastos = 'solo_iva') then
    raise exception 'Es un comprobante solo para el crédito fiscal: no se paga.';
  end if;
  -- Dos pagos del mismo proveedor a la vez no gastan dos veces el mismo saldo a favor.
  if v_prov is not null then
    perform pg_advisory_xact_lock(hashtext('pagos_proveedor:' || v_prov::text));
  end if;

  -- Forma, cuenta y cheques.
  if v_forma.tipo = 'saldo_a_favor' then
    -- Sin importe, se usa todo el saldo a favor.
    v_afavor := v_afavor + v_importe;
    v_importe := 0;
    if v_afavor = 0 then
      v_todo_favor := true;
      v_afavor := case when v_prov is null then 0 else proveedores_saldo_favor(v_prov) end;
      if v_afavor <= 0 then
        raise exception 'El proveedor no tiene saldo a favor.';
      end if;
    end if;
  elsif v_terceros then
    -- Cheques de la cartera: el importe es su suma.
    if jsonb_typeof(p_pago->'cheque_ids') is distinct from 'array' or jsonb_array_length(p_pago->'cheque_ids') = 0 then
      raise exception 'Elegí los cheques de la cartera con los que pagás.';
    end if;
    select array_agg(distinct x::uuid) into v_ch_ids from jsonb_array_elements_text(p_pago->'cheque_ids') x;
    if jsonb_array_length(p_pago->'cheque_ids') <> cardinality(v_ch_ids) then
      raise exception 'Un cheque aparece dos veces en el pago: dejalo una sola vez.';
    end if;
    perform 1 from cheques where id = any(v_ch_ids) order by id for update;
    if (select count(*) from cheques where id = any(v_ch_ids) and tipo in ('terceros', 'echeq_terceros')) <> cardinality(v_ch_ids) then
      raise exception 'No encontramos alguno de los cheques. Recargá la página.';
    end if;
    select numero, estado into r from cheques where id = any(v_ch_ids) and estado <> 'en_cartera' order by numero limit 1;
    if found then
      raise exception 'El cheque N° % ya no está en la cartera (está %). Recargá la página.', r.numero, _cheque_estado_texto(r.estado);
    end if;
    select sum(importe) into v_importe from cheques where id = any(v_ch_ids);
  else
    if v_propio then
      if jsonb_typeof(v_cheques) <> 'array' or jsonb_array_length(v_cheques) = 0 then
        raise exception 'Cargá los cheques que entregás: número, fecha de cobro e importe.';
      end if;
      for r in select x from jsonb_array_elements(v_cheques) x loop
        v_txt := nullif(btrim(r.x->>'numero'), '');
        if v_txt is null then
          raise exception 'Poné el número de cada cheque.';
        end if;
        if coalesce(nullif(r.x->>'importe', '')::numeric, 0) <= 0 then
          raise exception 'El importe del cheque N° % tiene que ser mayor que cero.', v_txt;
        end if;
        if nullif(r.x->>'fecha_cobro', '') is null then
          raise exception 'Poné la fecha de cobro del cheque N° %.', v_txt;
        end if;
        if (r.x->>'fecha_cobro')::date < coalesce(nullif(r.x->>'fecha_emision', '')::date, v_fecha) then
          raise exception 'La fecha de cobro del cheque N° % no puede ser anterior a su emisión.', v_txt;
        end if;
      end loop;
      select btrim(x->>'numero') into v_txt from jsonb_array_elements(v_cheques) x
      group by btrim(x->>'numero') having count(*) > 1 limit 1;
      if v_txt is not null then
        raise exception 'El cheque N° % está dos veces en el pago.', v_txt;
      end if;
      select round(sum((x->>'importe')::numeric), 2) into v_importe from jsonb_array_elements(v_cheques) x;
    end if;
    if v_importe <= 0 then
      raise exception 'El importe tiene que ser mayor que cero.';
    end if;
    select * into v_cuenta from cajas where id = nullif(p_pago->>'cuenta_id', '')::uuid;
    if not found then
      raise exception 'Elegí de qué cuenta sale la plata.';
    end if;
    if not _forma_cuenta_valida(v_forma.tipo, v_cuenta.tipo) then
      raise exception 'Con % la plata sale de una cuenta de tipo %: % es de tipo %.',
        v_forma.nombre, _forma_cuenta_texto(v_forma.tipo), v_cuenta.nombre, v_cuenta.tipo;
    end if;
    if v_forma.tipo = 'tarjeta' then
      v_cuotas := coalesce(v_cuotas, 1);
      if v_cuotas not between 1 and 24 then
        raise exception 'Las cuotas van de 1 a 24.';
      end if;
    end if;
    if v_propio then
      select c.numero into v_txt from cheques c
      where c.cuenta_id = v_cuenta.id and c.tipo in ('propio', 'echeq_propio') and c.estado <> 'anulado'
        and btrim(c.numero) in (select btrim(x->>'numero') from jsonb_array_elements(v_cheques) x)
      limit 1;
      if v_txt is not null then
        raise exception 'El cheque N° % de % ya está cargado.', v_txt, v_cuenta.nombre;
      end if;
    end if;
  end if;

  -- Saldo a favor.
  if v_afavor < 0 then
    raise exception 'El saldo a favor que se usa no puede ser negativo.';
  end if;
  if v_afavor > 0 then
    v_saldo_f := case when v_prov is null then 0 else proveedores_saldo_favor(v_prov) end;
    if v_saldo_f <= 0 then
      raise exception 'El proveedor no tiene saldo a favor.';
    end if;
    if v_afavor > v_saldo_f then
      raise exception 'El proveedor tiene % a favor: no alcanza para usar %.', _compras_pesos_txt(v_saldo_f), _compras_pesos_txt(v_afavor);
    end if;
  end if;

  -- Aplicaciones.
  create temp table if not exists _aplic (gasto_id uuid, nc boolean, saldo numeric, monto numeric, orden int) on commit drop;
  truncate _aplic;
  insert into _aplic (gasto_id, nc, saldo, monto, orden)
  select g.id, coalesce(g.comprobante_tipo = 'NC', false), g.monto - _gasto_pagado(g.id),
         round(nullif(x->>'monto', '')::numeric, 2),
         row_number() over (order by coalesce(g.comprobante_tipo = 'NC', false) desc, coalesce(
           (select min(v.fecha) from gastos_vencimientos_saldo(g.id) v where v.saldo > 0), g.fecha_vencimiento, g.fecha), g.fecha, g.id)
  from jsonb_array_elements(p_aplicaciones) x
  join gastos g on g.id = (x->>'gasto_id')::uuid;

  if exists (select 1 from _aplic where saldo <= 0) then
    raise exception 'Uno de los gastos ya está pagado. Recargá la página para verlo al día.';
  end if;

  if not exists (select 1 from _aplic where not nc) then
    raise exception 'Una nota de crédito no se paga sola: se descuenta al pagarle una factura del proveedor.';
  end if;

  -- «Saldo a favor» sin importe: solo lo que falta, el resto queda a favor.
  if v_todo_favor then
    v_afavor := least(v_afavor, greatest(coalesce((select sum(case when nc then -saldo else saldo end) from _aplic), 0), 0));
  end if;

  v_auto := not exists (select 1 from _aplic where monto is not null);
  if v_auto then
    v_disp := v_importe + v_afavor;
    for r in select * from _aplic order by orden loop
      if r.nc then
        update _aplic set monto = -r.saldo where gasto_id = r.gasto_id;
        v_disp := v_disp + r.saldo;
      else
        update _aplic set monto = least(r.saldo, greatest(v_disp, 0)) where gasto_id = r.gasto_id;
        v_falta := v_falta + r.saldo;
        v_disp := v_disp - least(r.saldo, greatest(v_disp, 0));
      end if;
    end loop;
    if v_disp > 0.004 then
      v_neto := v_falta - coalesce((select sum(saldo) from _aplic where nc), 0) - v_afavor;
      if v_neto < 0 then
        raise exception 'Las notas de crédito elegidas superan a las facturas: elegí más facturas o menos notas de crédito.';
      end if;
      -- Con cheques de terceros el sobrante queda a favor del proveedor.
      if not v_terceros then
        raise exception 'El importe supera lo que falta pagar (%).', _compras_pesos_txt(v_neto);
      end if;
    end if;
    delete from _aplic where monto = 0;
  else
    for r in select * from _aplic loop
      if r.monto is null then
        raise exception 'Poné cuánto se aplica a cada gasto (o a ninguno, para repartir solo).';
      end if;
      if r.nc and (r.monto >= 0 or -r.monto > r.saldo + 0.004) then
        raise exception 'Una nota de crédito se aplica en negativo y hasta su saldo (%).', _compras_pesos_txt(r.saldo);
      end if;
      if not r.nc and (r.monto <= 0 or r.monto > r.saldo + 0.004) then
        raise exception 'A un gasto se le aplica más de cero y hasta lo que falta pagar (%).', _compras_pesos_txt(r.saldo);
      end if;
    end loop;
    select sum(monto) into v_suma from _aplic;
    if v_terceros and v_suma > v_importe + v_afavor + 0.004 then
      raise exception 'Lo que aplicás (%) supera los cheques% (%).',
        _compras_pesos_txt(v_suma), case when v_afavor > 0 then ' más el saldo a favor' else '' end, _compras_pesos_txt(v_importe + v_afavor);
    end if;
    if not v_terceros and abs(v_suma - (v_importe + v_afavor)) > 0.004 then
      raise exception 'Lo que aplicás (%) no coincide con lo que pagás más el saldo a favor (%).',
        _compras_pesos_txt(v_suma), _compras_pesos_txt(v_importe + v_afavor);
    end if;
  end if;

  select bool_or(not nc and monto > 0) into v_positivo from _aplic;
  if not coalesce(v_positivo, false) then
    raise exception 'Elegí al menos un gasto para pagar (una nota de crédito sola no se paga).';
  end if;

  perform set_config('app.pago_cheques', 'on', true);
  insert into pagos (fecha, proveedor_id, forma_pago, cuenta_id, importe, comprobante_url, nota, origen)
  values (v_fecha, v_prov, v_forma.nombre,
          case when v_forma.tipo = 'saldo_a_favor' or v_terceros then null else v_cuenta.id end, v_importe,
          nullif(btrim(p_pago->>'comprobante_url'), ''), nullif(btrim(p_pago->>'nota'), ''), 'app')
  returning id into v_id;
  perform set_config('app.pago_cheques', '', true);
  insert into gastos_pagos (pago_id, gasto_id, monto) select v_id, gasto_id, monto from _aplic;

  if v_propio then
    insert into cheques (tipo, numero, cuenta_id, banco, importe, fecha_emision, fecha_cobro, estado, pago_id)
    select case when v_forma.tipo = 'echeq_propio' then 'echeq_propio' else 'propio' end,
           btrim(x->>'numero'), v_cuenta.id, coalesce(v_cuenta.banco, v_cuenta.nombre), round((x->>'importe')::numeric, 2),
           coalesce(nullif(x->>'fecha_emision', '')::date, v_fecha), (x->>'fecha_cobro')::date, 'entregado', v_id
    from jsonb_array_elements(v_cheques) x;
  elsif v_terceros then
    update cheques set estado = 'endosado', pago_id = v_id, updated_at = now() where id = any(v_ch_ids);
  elsif v_forma.tipo = 'tarjeta' then
    -- Desde el mes siguiente, o desde el mismo si la compra es antes del cierre de la tarjeta. El redondeo, en la última.
    v_mes1 := date_trunc('month', v_fecha)::date
              + case when v_cuenta.dia_cierre is not null and extract(day from v_fecha) < v_cuenta.dia_cierre then 0 else 1 end * interval '1 month';
    v_cuota := round(v_importe / v_cuotas, 2);
    insert into tarjeta_cuotas (pago_id, nro, mes, importe)
    select v_id, k, (v_mes1 + (k - 1) * interval '1 month')::date,
           case when k = v_cuotas then v_importe - v_cuota * (v_cuotas - 1) else v_cuota end
    from generate_series(1, v_cuotas) k;
  end if;

  for r in select gasto_id from _aplic loop
    perform gastos_recalcular_estado(r.gasto_id);
  end loop;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_guardar(p_id uuid DEFAULT NULL::uuid, p_fecha date DEFAULT NULL::date, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_forma_pago text DEFAULT NULL::text, p_observaciones text DEFAULT NULL::text, p_pago jsonb DEFAULT NULL::jsonb, p_fecha_vencimiento date DEFAULT NULL::date, p_comprobante jsonb DEFAULT NULL::jsonb, p_sin_proveedor_motivo text DEFAULT NULL::text, p_periodo text DEFAULT NULL::text, p_reparto jsonb DEFAULT NULL::jsonb, p_vencimientos jsonb DEFAULT NULL::jsonb, p_motivo text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pago_cta   uuid;
  v_pago_ftipo text;
  v_gasto   gastos%rowtype;
  v_factura compras_facturas%rowtype;
  v_id      uuid;
  v_monto   numeric := round(p_monto, 2);
  v_pagado  numeric;
  v_cuenta  text := nullif(btrim(p_cuenta), '');
  v_c       jsonb := coalesce(p_comprobante, '{}'::jsonb);
  v_tipo    text := nullif(btrim(v_c->>'tipo'), '');
  v_numero  text := _comprobante_normalizar(v_c->>'numero');
  v_cmotivo text := nullif(btrim(v_c->>'motivo'), '');
  v_neto    numeric := round(nullif(v_c->>'neto', '')::numeric, 2);
  v_i21     numeric := round(nullif(v_c->>'iva_21', '')::numeric, 2);
  v_i105    numeric := round(nullif(v_c->>'iva_10_5', '')::numeric, 2);
  v_i27     numeric := round(nullif(v_c->>'iva_27', '')::numeric, 2);
  v_piva    numeric := round(nullif(v_c->>'percep_iva', '')::numeric, 2);
  v_piibb   numeric := round(nullif(v_c->>'percep_iibb', '')::numeric, 2);
  v_otros   numeric := round(nullif(v_c->>'otros', '')::numeric, 2);
  v_spmot   text := nullif(btrim(p_sin_proveedor_motivo), '');
  v_periodo text := nullif(btrim(p_periodo), '');
  v_suma    numeric;
begin
  if not _gastos_cargar() then
    raise exception 'No tenés permiso para cargar gastos.';
  end if;
  if p_fecha is null then
    raise exception 'Elegí la fecha del gasto.';
  end if;
  if nullif(btrim(p_local), '') is null then
    raise exception 'Elegí el local al que corresponde el gasto.';
  end if;
  if v_monto is null or v_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a 0.';
  end if;
  if nullif(btrim(p_forma_pago), '') is null then
    raise exception 'Elegí la forma de pago.';
  end if;
  if v_periodo is not null and v_periodo !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'El período va como AAAA-MM (por ejemplo 2026-10).';
  end if;

  -- Comprobante (si viene; en el alta manual es obligatorio, más abajo).
  if p_comprobante is not null then
    if v_tipo is null or v_tipo not in ('A', 'B', 'C', 'NC', 'ticket', 'sin_factura') then
      raise exception 'Elegí el tipo de comprobante.';
    end if;
    if v_tipo in ('A', 'B', 'C', 'NC') and v_numero is null then
      raise exception 'Falta el número del comprobante.';
    end if;
    if v_tipo = 'sin_factura' and v_cmotivo is null then
      raise exception 'Contá por qué no hay factura.';
    end if;
    if v_tipo not in ('A', 'NC') or v_neto is null then
      v_neto := null; v_i21 := null; v_i105 := null; v_i27 := null; v_piva := null; v_piibb := null; v_otros := null;
    else
      v_suma := v_neto + coalesce(v_i21, 0) + coalesce(v_i105, 0) + coalesce(v_i27, 0) + coalesce(v_piva, 0)
                + coalesce(v_piibb, 0) + coalesce(v_otros, 0);
      if v_suma <> v_monto then
        raise exception 'El neto, el IVA y los impuestos suman %, y el monto es %.', _compras_pesos_txt(v_suma), _compras_pesos_txt(v_monto);
      end if;
    end if;
    if v_tipo <> 'sin_factura' then v_cmotivo := null; end if;
  end if;

  if p_proveedor_id is not null then
    v_spmot := null;
  end if;

  -- Alta
  if p_id is null then
    if v_cuenta is null then
      raise exception 'Elegí la cuenta del gasto.';
    end if;
    if p_comprobante is null then
      raise exception 'Elegí el tipo de comprobante.';
    end if;
    if p_proveedor_id is null and v_spmot is null then
      raise exception 'Elegí el proveedor, o marcá «Sin proveedor» y contá por qué.';
    end if;
    if not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
      raise exception 'Ese local no está en la lista de locales. Recargá la página y elegí de nuevo.';
    end if;
    if p_pago is not null and (
      nullif(p_pago->>'fecha_pago', '') is null or nullif(btrim(p_pago->>'caja'), '') is null
    ) then
      raise exception 'Para cargarlo como pagado, elegí la fecha de pago y la caja.';
    end if;

    insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, observaciones,
                        created_by, fecha_vencimiento, origen, periodo,
                        comprobante_tipo, comprobante_numero, comprobante_motivo, sin_proveedor_motivo,
                        neto, iva_21, iva_10_5, iva_27, percep_iva, percep_iibb, otros_impuestos)
    values (
      p_fecha, btrim(p_local), v_cuenta, p_proveedor_id, v_monto,
      btrim(p_forma_pago), 'Pendiente de pago', nullif(btrim(p_observaciones), ''), auth.uid(),
      p_fecha_vencimiento, 'manual', coalesce(v_periodo, to_char(p_fecha, 'YYYY-MM')),
      v_tipo, v_numero, v_cmotivo, v_spmot,
      v_neto, v_i21, v_i105, v_i27, v_piva, v_piibb, v_otros
    )
    returning id into v_id;

    perform _gastos_reparto_guardar(v_id, btrim(p_local), v_monto, p_reparto);
    perform _gastos_vencimientos_guardar(v_id, v_monto,
      coalesce(p_vencimientos, _gastos_vencimientos_por_plazo(p_proveedor_id, p_fecha, v_monto, p_fecha_vencimiento)));

    if p_pago is not null then
      -- 20-12: un comprobante solo para el crédito fiscal no se paga.
      if exists (select 1 from plan_cuentas where codigo = v_cuenta and uso_gastos = 'solo_iva') then
        raise exception 'Es un comprobante solo para el crédito fiscal: no se carga como pagado.';
      end if;
      -- G5: el pago es un documento con su aplicación. La cuenta viene por id o por el nombre de la caja,
      -- y tiene que existir y coincidir con la forma (las mismas reglas que pagos_registrar).
      if v_tipo = 'NC' then
        raise exception 'Una nota de crédito no se paga: es plata a favor con el proveedor y se descuenta al pagarle una factura.';
      end if;
      v_pago_cta := coalesce(nullif(p_pago->>'cuenta_id', '')::uuid, _cuenta_por_nombre(p_pago->>'caja'));
      if v_pago_cta is null then
        raise exception 'No encontramos la cuenta «%». Recargá la página y elegila de nuevo.', coalesce(p_pago->>'caja', '');
      end if;
      select tipo into v_pago_ftipo from formas_pago where nombre = btrim(p_forma_pago);
      if v_pago_ftipo in ('cta_cte', 'cheque_terceros', 'saldo_a_favor') then
        raise exception 'Con «%» no se carga como pagado: cargalo pendiente y pagalo desde la Agenda de pagos.', btrim(p_forma_pago);
      end if;
      if not _forma_cuenta_valida(v_pago_ftipo, (select tipo from cajas where id = v_pago_cta)) then
        raise exception 'Con % la plata sale de una cuenta de tipo %: % es de tipo %.', btrim(p_forma_pago),
          _forma_cuenta_texto(v_pago_ftipo), (select nombre from cajas where id = v_pago_cta), (select tipo from cajas where id = v_pago_cta);
      end if;
      perform _pago_crear((p_pago->>'fecha_pago')::date, p_proveedor_id, btrim(p_forma_pago),
              v_pago_cta, v_monto,
              nullif(btrim(p_pago->>'comprobante_url'), ''), 'app', null, v_id, v_monto);
      perform gastos_recalcular_estado(v_id);
    end if;
    return v_id;
  end if;

  -- Edición
  select * into v_gasto from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Puede que alguien lo haya eliminado: recargá la página.';
  end if;
  if v_gasto.estado = 'Anulado' then
    raise exception 'Este gasto está anulado: no se edita.';
  end if;
  -- Un gasto de Fudo se clasifica en la app (o queda sin clasificar); el resto lo manda Fudo.
  if v_gasto.origen = 'fudo' then
    if v_monto <> v_gasto.monto or p_proveedor_id is distinct from v_gasto.proveedor_id
       or p_fecha <> v_gasto.fecha or btrim(p_local) <> v_gasto.local then
      raise exception 'Este gasto viene de Fudo: el monto, la fecha, el local y el proveedor se corrigen en Fudo.';
    end if;
  else
    if v_cuenta is null then
      raise exception 'Elegí la cuenta del gasto.';
    end if;
    -- Los que ya se cargaron con el modelo nuevo siguen pidiendo proveedor o motivo.
    if (v_gasto.comprobante_tipo is not null or p_comprobante is not null)
       and v_gasto.origen in ('manual', 'recurrente') and p_proveedor_id is null and v_spmot is null then
      raise exception 'Elegí el proveedor, o marcá «Sin proveedor» y contá por qué.';
    end if;
  end if;

  select * into v_factura from compras_facturas where gasto_id = v_gasto.id;
  if found and (v_monto <> v_gasto.monto or p_proveedor_id is distinct from v_gasto.proveedor_id) then
    raise exception 'Este gasto salió de la factura %: el monto y el proveedor se corrigen en la factura.', v_factura.numero;
  end if;

  if btrim(p_local) <> v_gasto.local
     and not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
    raise exception 'Ese local no está en la lista de locales. Recargá la página y elegí de nuevo.';
  end if;

  v_pagado := _gasto_pagado(v_gasto.id);
  if v_pagado > 0 and p_proveedor_id is distinct from v_gasto.proveedor_id then
    raise exception 'Este gasto ya tiene pagos: el proveedor no se cambia. Si está mal, anulá los pagos primero.';
  end if;
  if v_monto < v_pagado then
    raise exception 'Ya se pagaron % de este gasto: el monto no puede ser menor. Si un pago está mal, anulalo primero.',
      _compras_pesos_txt(v_pagado);
  end if;
  -- Clasificar por primera vez (20-12): ponerle cuenta a uno que no tenía (de Fudo o cargado por el
  -- local) no pide motivo aunque tenga pagos: no cambia la plata ni el mes. Misma regla que
  -- lib/gastos/clasificar.ts. Cualquier otro cambio de un gasto con pagos sigue pidiendo motivo.
  if v_pagado > 0 and not (
       v_gasto.cuenta is null and v_cuenta is not null
       and v_monto = v_gasto.monto and p_fecha = v_gasto.fecha and btrim(p_local) = v_gasto.local
       and btrim(p_forma_pago) = v_gasto.forma_pago
       and coalesce(v_periodo, v_gasto.periodo, to_char(p_fecha, 'YYYY-MM')) = coalesce(v_gasto.periodo, to_char(v_gasto.fecha, 'YYYY-MM'))
     ) then
    if nullif(btrim(p_motivo), '') is null then
      raise exception 'Este gasto ya tiene pagos: contá por qué lo cambiás.';
    end if;
    perform _motivo(p_motivo);
  end if;
  if p_vencimientos is null and v_monto <> v_gasto.monto
     and (select count(*) from gastos_vencimientos where gasto_id = v_gasto.id) > 1 then
    raise exception 'Cambió el monto: revisá los vencimientos para que sumen el total.';
  end if;

  update gastos
    set fecha = p_fecha,
        local = btrim(p_local),
        cuenta = v_cuenta,
        proveedor_id = p_proveedor_id,
        monto = v_monto,
        forma_pago = btrim(p_forma_pago),
        observaciones = nullif(btrim(p_observaciones), ''),
        fecha_vencimiento = case when p_vencimientos is null then p_fecha_vencimiento else fecha_vencimiento end,
        a_confirmar = false,
        periodo = coalesce(v_periodo, periodo, to_char(p_fecha, 'YYYY-MM')),
        sin_proveedor_motivo = v_spmot,
        comprobante_tipo = case when p_comprobante is null then comprobante_tipo else v_tipo end,
        comprobante_numero = case when p_comprobante is null then comprobante_numero else v_numero end,
        comprobante_motivo = case when p_comprobante is null then comprobante_motivo else v_cmotivo end,
        neto = case when p_comprobante is null then neto else v_neto end,
        iva_21 = case when p_comprobante is null then iva_21 else v_i21 end,
        iva_10_5 = case when p_comprobante is null then iva_10_5 else v_i105 end,
        iva_27 = case when p_comprobante is null then iva_27 else v_i27 end,
        percep_iva = case when p_comprobante is null then percep_iva else v_piva end,
        percep_iibb = case when p_comprobante is null then percep_iibb else v_piibb end,
        otros_impuestos = case when p_comprobante is null then otros_impuestos else v_otros end
    where id = v_gasto.id;

  if p_reparto is not null then
    perform _gastos_reparto_guardar(v_gasto.id, btrim(p_local), v_monto, p_reparto);
  end if;
  if p_vencimientos is not null then
    perform _gastos_vencimientos_guardar(v_gasto.id, v_monto, p_vencimientos);
  end if;

  perform gastos_recalcular_estado(v_gasto.id);
  perform _motivo(null);
  return v_gasto.id;
end;
$function$;
