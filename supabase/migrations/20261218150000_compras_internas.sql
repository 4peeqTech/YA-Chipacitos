-- Etapa 0 de la salida (18-12): las compras de los locales a la fábrica dejan de ser deuda.
--
-- Nico (respuesta 6 del 18-12): lo que los locales le compran a la fábrica y a la
-- churrería, y cargan en Fudo como gasto, se paga con la liquidación semanal, no con
-- la agenda. Hoy suman $258 M «vencidos» y dejan la proyección en rojo.
--
-- El plan de cuentas de Nico ya tiene 5.1.04 Compras internas. Sus dos cuentas pasan a
-- un uso propio, «compra_interna»: siguen siendo un costo del local (Resumen por local,
-- estado de resultados), pero no son plata que se le deba a un proveedor. Por eso salen
-- de la agenda, de la proyección, de lo pendiente y de lo vencido, y del «gastado» del
-- grupo (van aparte). Se marcan desde Clasificar Fudo: Ceci puede cambiar cualquier nombre.

-- 1. El uso nuevo
alter table public.plan_cuentas drop constraint if exists plan_cuentas_uso_gastos_check;
alter table public.plan_cuentas add constraint plan_cuentas_uso_gastos_check
  check (uso_gastos in ('gasto', 'otro_pago', 'compra_interna'));
update public.plan_cuentas set uso_gastos = 'compra_interna' where codigo in ('5.1.04.01', '5.1.04.02');

-- 2. Los nombres de Fudo que son compras a la fábrica o a la churrería (sin categoría en Fudo:
--    los que tienen categoría, como «Cubre franco», tienen su propia equivalencia).
insert into public.gastos_fudo_equivalencias (etiqueta, texto, cuenta)
select _gastos_fudo_etiqueta(null, t), t, '5.1.04.01'
from unnest(array['Mayorista Ya! Chipacitos', 'Ya! Mayorista', 'Sucursal Ya! Chipacitos', 'Churros Tubo']) t
on conflict (etiqueta) do nothing;

-- 3. Reclasificación única de los que ya están cargados. Es por el cambio del plan de cuentas,
--    no una edición: incluye los meses cerrados (en producción todavía no hay ninguno), así que
--    el control de mes cerrado se apaga solo para este update. Los clasificados a mano no se tocan.
select set_config('gastos.por_equivalencia', 'on', true);
alter table public.gastos disable trigger gastos_zz_periodo;
update public.gastos g set cuenta = e.cuenta
from public.gastos_fudo_equivalencias e
where e.cuenta = '5.1.04.01'
  and g.origen = 'fudo'
  and e.etiqueta = _gastos_fudo_etiqueta(g.fudo_categoria, g.fudo_proveedor)
  and (g.cuenta is null or g.cuenta_automatica)
  and g.cuenta is distinct from e.cuenta;
alter table public.gastos enable trigger gastos_zz_periodo;
select set_config('gastos.por_equivalencia', '', true);

-- 4. Una compra interna no «vence»: se cancela en la liquidación.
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
    (g.estado = ANY (ARRAY['Pendiente de pago'::text, 'Parcial'::text])) AND g.fecha_vencimiento < CURRENT_DATE AND g.comprobante_tipo IS DISTINCT FROM 'NC'::text AND cu.uso_gastos IS DISTINCT FROM 'compra_interna'::text AS vencido,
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

-- 5. Agenda y proyección: sin compras internas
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
    and cu.uso_gastos is distinct from 'compra_interna'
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
    and cu.uso_gastos is distinct from 'compra_interna'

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

-- 6. Resumen de Gastos: lo pendiente y lo gastado sin compras internas; ellas aparte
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
    'pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and uso_gastos is distinct from 'compra_interna'), 0),
    -- Cuántos falta pagar: una NC no se paga (el monto pendiente sí la resta).
    'pendientes_count', (select count(*) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and signo = 1 and uso_gastos is distinct from 'compra_interna'),
    'internas_pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and uso_gastos = 'compra_interna'), 0),
    'pagado_periodo', coalesce((
      select sum(a.monto)
      from gastos_pagos a
      join pagos p on p.id = a.pago_id
      join v_gastos g on g.id = a.gasto_id
      where p.anulado_en is null and g.estado <> 'Anulado'
        and (p_desde is null or p.fecha >= p_desde) and (p_hasta is null or p.fecha <= p_hasta)
    ), 0),
    'total_periodo', coalesce((select sum(costo) from periodo where uso_gastos is null or uso_gastos = 'gasto'), 0),
    'gastos_periodo', (select count(*) from periodo where uso_gastos is null or uso_gastos = 'gasto'),
    'internas_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'compra_interna'), 0),
    'internas_count', (select count(*) from periodo where uso_gastos = 'compra_interna'),
    'otros_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'otro_pago'), 0),
    'otros_count', (select count(*) from periodo where uso_gastos = 'otro_pago'),
    'sin_clasificar_count', (select count(*) from periodo where cuenta is null),
    'filtrado_total', coalesce((select sum(signo * monto) from gastos_listar(p_desde, p_hasta, p_estado, p_local, p_q, p_origen, 'nuevos', p_cuenta) where estado <> 'Anulado'), 0)
  );
$function$;

-- 7. Lista: «Pendientes de pago» sin compras internas; filtro de cuenta «internas»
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
          when 'pendientes' then v.estado in ('Pendiente de pago', 'Parcial') and v.uso_gastos is distinct from 'compra_interna'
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
