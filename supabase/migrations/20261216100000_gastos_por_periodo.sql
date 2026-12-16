-- Respuesta de Santiago (16-12) a la pregunta de Nico: la lista de Gastos y el Resumen por
-- local suman cada gasto por su período (el mes al que se imputa), no por la fecha de la
-- factura. Como el cierre de mes. La luz de octubre con factura del 5/11 suma en octubre.
--
-- Un rango de fechas se lee como los meses que toca: del 10/11 al 20/11 = noviembre.
-- Los gastos viejos no tienen período cargado: vale el mes de su fecha (sin tocar datos).
-- «Pagado en el período» sigue contando por la fecha del pago.
-- Las definiciones salen de pg_get_functiondef de dev (vigentes al 16-12); solo cambia el filtro.

-- 1. Lista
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
          when 'pendientes' then v.estado in ('Pendiente de pago', 'Parcial')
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

-- 2. Totales de la lista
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
    'pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial')), 0),
    -- Cuántos falta pagar: una NC no se paga (el monto pendiente sí la resta).
    'pendientes_count', (select count(*) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and signo = 1),
    'pagado_periodo', coalesce((
      select sum(a.monto)
      from gastos_pagos a
      join pagos p on p.id = a.pago_id
      join v_gastos g on g.id = a.gasto_id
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
$function$;

-- 3. Resumen por local: la vista expone el período resuelto (la API filtra por él)
create or replace view public.v_gastos_costo_unidad with (security_invoker = true) as
SELECT g.id AS gasto_id,
    g.fecha,
    COALESCE(g.periodo, to_char(g.fecha::timestamp, 'YYYY-MM')) AS periodo,
    u.unidad,
    g.cuenta,
    g.categoria,
    cu.uso_gastos,
    round(
        CASE
            WHEN g.comprobante_tipo = 'NC'::text THEN '-1'::integer
            ELSE 1
        END::numeric *
        CASE
            WHEN g.neto IS NOT NULL AND _gastos_unidad_ri(u.unidad) THEN g.neto + COALESCE(g.otros_impuestos, 0::numeric)
            ELSE g.monto
        END * u.fraccion, 2) AS costo
   FROM gastos g
     LEFT JOIN plan_cuentas cu ON cu.codigo = g.cuenta
     CROSS JOIN LATERAL ( SELECT r.unidad,
            COALESCE(r.porcentaje / 100::numeric, r.importe / NULLIF(g.monto, 0::numeric)) AS fraccion
           FROM gastos_reparto r
          WHERE r.gasto_id = g.id
        UNION ALL
         SELECT g.local,
            1::numeric AS "numeric"
          WHERE NOT (EXISTS ( SELECT 1
                   FROM gastos_reparto r
                  WHERE r.gasto_id = g.id))) u
  WHERE g.estado <> 'Anulado'::text AND NOT g.en_espera;
