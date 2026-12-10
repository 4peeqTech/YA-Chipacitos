-- Down de 20261210200000_gastos_mes_cerrado (G9). Deja Gastos como en G8 (20261210190000).
-- Los gastos de Fudo que hayan quedado en espera vuelven a contar (en_espera se pone en false) y
-- lo pendiente de Fudo (fudo_espera) se pierde: la siguiente sincronización lo vuelve a aplicar.
begin;

drop trigger if exists gastos_zz_periodo on public.gastos;
drop trigger if exists gastos_reparto_zz_periodo on public.gastos_reparto;
drop trigger if exists gastos_pagos_zz_espera on public.gastos_pagos;
drop trigger if exists pagos_zz_periodo on public.pagos;
drop trigger if exists cobros_zz_periodo on public.cobros;
drop trigger if exists movimientos_cuentas_zz_periodo on public.movimientos_cuentas;
drop trigger if exists ajustes_saldo_zz_periodo on public.ajustes_saldo;
drop trigger if exists cheques_zz_periodo on public.cheques;

update public.gastos set en_espera = false where en_espera;

drop function if exists public.gastos_listar(date, date, text, text, text, text, text, text);
drop view if exists public.v_gastos;
drop view if exists public.v_gastos_todos;
create view public.v_gastos as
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
    ((
        CASE
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END)::numeric * COALESCE(pg.pagado, (0)::numeric)) AS pagado,
    GREATEST((g.monto - ((
        CASE
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END)::numeric * COALESCE(pg.pagado, (0)::numeric))), (0)::numeric) AS saldo,
    COALESCE(pg.pagos, (0)::bigint) AS pagos,
    COALESCE(adj.adjuntos, (0)::bigint) AS adjuntos,
    ((g.estado = ANY (ARRAY['Pendiente de pago'::text, 'Parcial'::text])) AND (g.fecha_vencimiento < CURRENT_DATE) AND (g.comprobante_tipo IS DISTINCT FROM 'NC'::text)) AS vencido,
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
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END AS signo,
    COALESCE(co.costo, (0)::numeric) AS costo,
    COALESCE(rep.reparto, '[]'::jsonb) AS reparto,
    COALESCE(ven.vencimientos, '[]'::jsonb) AS vencimientos
   FROM (((((((((((((gastos g
     LEFT JOIN plan_cuentas cu ON ((cu.codigo = g.cuenta)))
     LEFT JOIN proveedores pr ON ((pr.id = g.proveedor_id)))
     LEFT JOIN profiles pc ON ((pc.id = g.created_by)))
     LEFT JOIN profiles pa ON ((pa.id = g.anulado_por)))
     LEFT JOIN compras_facturas f ON ((f.gasto_id = g.id)))
     LEFT JOIN compras_pedidos ped ON ((ped.id = f.pedido_id)))
     LEFT JOIN LATERAL ( SELECT sum(a.monto) AS pagado,
            count(*) AS pagos
           FROM (gastos_pagos a
             JOIN pagos p ON ((p.id = a.pago_id)))
          WHERE ((a.gasto_id = g.id) AND (p.anulado_en IS NULL))) pg ON (true))
     LEFT JOIN LATERAL ( SELECT p.fecha,
            c.nombre AS caja,
            p.comprobante_url,
            p.forma_pago,
            p.registrado_por
           FROM ((gastos_pagos a
             JOIN pagos p ON ((p.id = a.pago_id)))
             LEFT JOIN cajas c ON ((c.id = p.cuenta_id)))
          WHERE ((a.gasto_id = g.id) AND (p.anulado_en IS NULL))
          ORDER BY p.fecha DESC, p.created_at DESC
         LIMIT 1) up ON (true))
     LEFT JOIN profiles pp ON ((pp.id = up.registrado_por)))
     LEFT JOIN LATERAL ( SELECT count(*) AS adjuntos
           FROM gastos_adjuntos a
          WHERE (a.gasto_id = g.id)) adj ON (true))
     LEFT JOIN LATERAL ( SELECT sum(c.costo) AS costo
           FROM v_gastos_costo_unidad c
          WHERE (c.gasto_id = g.id)) co ON (true))
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) ORDER BY r.unidad) AS reparto
           FROM gastos_reparto r
          WHERE (r.gasto_id = g.id)) rep ON (true))
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) ORDER BY v.nro) AS vencimientos
           FROM gastos_vencimientos v
          WHERE (v.gasto_id = g.id)) ven ON (true))
  WHERE es_admin();
grant all on public.v_gastos to anon, authenticated, service_role;


CREATE OR REPLACE FUNCTION public.gastos_listar(p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_estado text DEFAULT 'todos'::text, p_local text DEFAULT NULL::text, p_q text DEFAULT NULL::text, p_origen text DEFAULT NULL::text, p_orden text DEFAULT 'nuevos'::text, p_cuenta text DEFAULT NULL::text)
 RETURNS SETOF v_gastos
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select v.*
  from v_gastos v
  where (p_desde is null or v.fecha >= p_desde)
    and (p_hasta is null or v.fecha <= p_hasta)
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

grant execute on function public.gastos_listar(date, date, text, text, text, text, text, text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.gastos_resumen(p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_estado text DEFAULT 'todos'::text, p_local text DEFAULT NULL::text, p_q text DEFAULT NULL::text, p_origen text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with periodo as (
    select monto, costo, signo, uso_gastos, cuenta, origen from v_gastos
    where estado <> 'Anulado' and (p_desde is null or fecha >= p_desde) and (p_hasta is null or fecha <= p_hasta)
  )
  select jsonb_build_object(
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
  where g.estado in ('Pendiente de pago', 'Parcial') and v.saldo > 0
  order by v.fecha, g.fecha, g.id, v.nro;
end;
$function$;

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
  if not _gastos_puede_sistema() then
    raise exception 'Solo un administrador puede generar los gastos que se repiten.';
  end if;
  -- Dos aperturas a la vez no generan dos veces (además del índice único).
  perform pg_advisory_xact_lock(hashtext('gastos_recurrentes'));

  for v_r in select * from gastos_recurrentes where activo loop
    v_mes := greatest(date_trunc('month', v_r.desde)::date, (date_trunc('month', v_hasta) - interval '11 months')::date);
    while v_mes <= v_hasta loop
      v_fecha := _gastos_dia_del_periodo(v_mes, v_r.dia_del_mes);
      exit when v_fecha > v_hasta or (v_r.hasta is not null and v_fecha > v_r.hasta);
      if v_fecha >= v_r.desde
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

CREATE OR REPLACE FUNCTION public.gastos_fudo_equivalencia_guardar(p_texto text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_etiqueta text := _gastos_fudo_etiqueta(p_texto, null);
  v_cuenta   text := nullif(btrim(p_cuenta), '');
  v_n        integer;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede clasificar los gastos de Fudo.';
  end if;
  if v_etiqueta is null then
    raise exception 'Falta lo que dice Fudo.';
  end if;
  perform set_config('gastos.por_equivalencia', 'on', true);

  if v_cuenta is null then
    delete from gastos_fudo_equivalencias where etiqueta = v_etiqueta;
    update gastos set cuenta = null
      where origen = 'fudo' and cuenta_automatica
        and _gastos_fudo_etiqueta(fudo_categoria, fudo_proveedor) = v_etiqueta;
    get diagnostics v_n = row_count;
  else
    if not _gastos_cuenta_valida(v_cuenta) then
      raise exception 'La cuenta % no se usa en Gastos. Elegí otra.', v_cuenta;
    end if;
    insert into gastos_fudo_equivalencias (etiqueta, texto, cuenta, actualizado_por)
    values (v_etiqueta, btrim(p_texto), v_cuenta, auth.uid())
    on conflict (etiqueta) do update
      set cuenta = excluded.cuenta, actualizado_por = excluded.actualizado_por, updated_at = now();
    update gastos set cuenta = v_cuenta
      where origen = 'fudo' and (cuenta is null or cuenta_automatica) and cuenta is distinct from v_cuenta
        and _gastos_fudo_etiqueta(fudo_categoria, fudo_proveedor) = v_etiqueta;
    get diagnostics v_n = row_count;
  end if;

  perform set_config('gastos.por_equivalencia', '', true);
  return v_n;
end;
$function$;

CREATE OR REPLACE FUNCTION public.fudo_cobros_aplicar(p_local text, p_desde date, p_hasta date, p_filas jsonb, p_origen text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caja   uuid;
  v_mp     uuid;
  v_n      int;
  v_total  numeric;
  v_nuevos int;
begin
  -- Una importación por local a la vez (el botón y el cron pueden coincidir): la segunda espera a la primera.
  perform pg_advisory_xact_lock(hashtext('fudo_cobros:' || p_local));
  if not exists (select 1 from locales_config where sucursal = p_local and tiene_fudo) then
    raise exception '% no usa Fudo.', p_local;
  end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 62 then
    raise exception 'El rango de cobros de Fudo tiene que ser de hasta 62 días.';
  end if;
  if exists (select 1 from jsonb_array_elements(coalesce(p_filas, '[]'::jsonb)) x
             where (x->>'fecha')::date not between p_desde and p_hasta) then
    raise exception 'Una fila de cobros de Fudo está fuera del rango %–%.', p_desde, p_hasta;
  end if;

  delete from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta;
  insert into fudo_cobros_dia (local, fecha, caja_fudo, medio, importe)
  select p_local, (x->>'fecha')::date, coalesce(btrim(x->>'caja_fudo'), ''), btrim(x->>'medio'), round(sum((x->>'importe')::numeric), 2)
  from jsonb_array_elements(coalesce(p_filas, '[]'::jsonb)) x
  where nullif(btrim(x->>'medio'), '') is not null
  group by 1, 2, 3, 4;
  get diagnostics v_n = row_count;
  select coalesce(sum(importe), 0) into v_total from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta;

  -- Los medios nuevos, con la cuenta propuesta.
  select c.id into v_caja from locales_config l join cajas c on c.nombre = l.caja_default where l.sucursal = p_local;
  select min(c.id::text)::uuid into v_mp from cajas c where c.tipo = 'mercado_pago' and c.unidad = p_local and coalesce(c.activo, true)
  having count(*) = 1;
  insert into cuentas_medios_fudo (local, medio, cuenta_id, no_suma)
  select p_local, m.medio,
         case when m.medio ~* '^efectivo' then v_caja
              when m.medio ~* 'mercado ?pago|\mqr\M|transfer' then v_mp end,
         m.medio !~* '^efectivo|mercado ?pago|\mqr\M|transfer' and m.medio ~* 'tarjeta|d[eé]bito|cr[eé]dito|visa|master|pedidos ?ya|rappi'
  from (select distinct medio from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta) m
  on conflict (local, medio) do nothing;
  get diagnostics v_nuevos = row_count;

  insert into fudo_cobros_sync (local, origen, desde, hasta, ok, filas, total)
  values (p_local, p_origen, p_desde, p_hasta, true, v_n, v_total);
  return jsonb_build_object('filas', v_n, 'total', v_total, 'medios_nuevos', v_nuevos);
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_fudo_aplicar(p_local text DEFAULT NULL::text, p_items jsonb DEFAULT '[]'::jsonb, p_completo boolean DEFAULT false, p_origen text DEFAULT 'boton'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caja      text;
  v_it        jsonb;
  v_pago      jsonb;
  v_g         gastos%rowtype;
  v_ids       text[] := '{}';
  v_pagos_ids text[];
  v_app       int;
  v_pagado    numeric;
  v_monto     numeric;
  v_fecha     date;
  v_nuevos    int := 0;
  v_cambiados int := 0;
  v_pagos     int := 0;
  v_anulados  int := 0;
  v_revisar   int := 0;
  v_res       jsonb;
begin
  if not _gastos_fudo_puede() then
    raise exception 'Solo un administrador puede sincronizar Fudo.';
  end if;
  select caja_default into v_caja from locales_config where sucursal = p_local and tiene_fudo;
  if not found then
    raise exception 'El local % no tiene Fudo.', coalesce(p_local, '(vacío)');
  end if;
  if jsonb_typeof(p_items) is distinct from 'array' then
    raise exception 'Los gastos de Fudo tienen que venir en una lista.';
  end if;

  -- Una sincronización por sucursal a la vez.
  perform pg_advisory_xact_lock(hashtext('gastos_fudo:' || p_local));

  for v_it in select * from jsonb_array_elements(p_items) loop
    continue when nullif(v_it->>'fudo_id', '') is null;
    v_ids := v_ids || (v_it->>'fudo_id');
    v_monto := round(coalesce((v_it->>'monto')::numeric, 0), 2);
    v_fecha := coalesce((v_it->>'fecha')::date, current_date);

    select * into v_g from gastos where local = p_local and fudo_id = v_it->>'fudo_id' for update;

    if not found then
      -- Uno cancelado que la app nunca vio no se trae.
      continue when coalesce((v_it->>'cancelado')::boolean, false) or v_monto <= 0;
      insert into gastos (fecha, local, monto, forma_pago, estado, origen, fudo_id, fudo_descripcion, fudo_categoria,
                          fudo_proveedor, fudo_estado, fudo_sincronizado_en, fecha_vencimiento)
      values (v_fecha, p_local, v_monto, coalesce(nullif(v_it->>'forma', ''), 'Cta. Cte.'), 'Pendiente de pago', 'fudo',
              v_it->>'fudo_id', nullif(btrim(v_it->>'descripcion'), ''), nullif(btrim(v_it->>'categoria'), ''),
              nullif(btrim(v_it->>'proveedor'), ''), v_it->>'estado', now(), (v_it->>'vencimiento')::date)
      returning * into v_g;
      v_nuevos := v_nuevos + 1;
    else
      if v_g.monto is distinct from v_monto
         or v_g.fecha is distinct from v_fecha
         or v_g.fudo_descripcion is distinct from nullif(btrim(v_it->>'descripcion'), '')
         or v_g.fudo_categoria is distinct from nullif(btrim(v_it->>'categoria'), '')
         or v_g.fudo_proveedor is distinct from nullif(btrim(v_it->>'proveedor'), '')
         or v_g.fudo_estado is distinct from v_it->>'estado' then
        v_cambiados := v_cambiados + 1;
      end if;
      update gastos
        set monto = case when v_monto > 0 then v_monto else monto end,
            fecha = v_fecha,
            fudo_descripcion = nullif(btrim(v_it->>'descripcion'), ''),
            fudo_categoria = nullif(btrim(v_it->>'categoria'), ''),
            fudo_proveedor = nullif(btrim(v_it->>'proveedor'), ''),
            fudo_estado = v_it->>'estado',
            fudo_sincronizado_en = now(),
            -- El vencimiento de Fudo entra solo si en la app no se cargó uno.
            fecha_vencimiento = coalesce(fecha_vencimiento, (v_it->>'vencimiento')::date)
        where id = v_g.id
        returning * into v_g;
    end if;

    select count(*) into v_app from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app';

    if coalesce((v_it->>'cancelado')::boolean, false) then
      if v_app = 0 then
        if v_g.estado <> 'Anulado' then
          update gastos set estado = 'Anulado', fudo_revisar = false where id = v_g.id;
          v_anulados := v_anulados + 1;
        end if;
      elsif not v_g.fudo_revisar then
        update gastos set fudo_revisar = true where id = v_g.id;
        v_revisar := v_revisar + 1;
      end if;
      continue;
    end if;

    -- Lo descancelaron en Fudo: vuelve a contar.
    if v_g.estado = 'Anulado' then
      update gastos set estado = 'Pendiente de pago' where id = v_g.id;
    end if;

    if v_app = 0 then
      -- Los pagos de Fudo que faltan, y se anulan los que ya no vienen.
      v_pagos_ids := '{}';
      for v_pago in select * from jsonb_array_elements(coalesce(v_it->'pagos', '[]'::jsonb)) loop
        continue when nullif(v_pago->>'id', '') is null or coalesce((v_pago->>'monto')::numeric, 0) <= 0;
        v_pagos_ids := v_pagos_ids || (v_pago->>'id');
        if not exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null) then
          perform _pago_crear(coalesce((v_pago->>'fecha')::date, v_g.fecha), v_g.proveedor_id,
                  coalesce(nullif(v_pago->>'forma', ''), 'Fudo'), _cuenta_por_nombre(v_caja),
                  round((v_pago->>'monto')::numeric, 2), null, 'fudo', v_pago->>'id', v_g.id, round((v_pago->>'monto')::numeric, 2));
          v_pagos := v_pagos + 1;
        else
          -- Corrige la fecha si cambió (A1: antes se guardaba un día antes).
          update pagos p
            set fecha = coalesce((v_pago->>'fecha')::date, v_g.fecha)
            from gastos_pagos a
            where a.pago_id = p.id and a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null
              and p.fecha is distinct from coalesce((v_pago->>'fecha')::date, v_g.fecha);
          if found then
            v_pagos := v_pagos + 1;
          end if;
        end if;
      end loop;
      update pagos p
        set anulado_en = now(), anulado_motivo = 'Ya no figura en Fudo.'
        from gastos_pagos a
        where a.pago_id = p.id and a.gasto_id = v_g.id and p.origen = 'fudo' and p.anulado_en is null
          and not (p.fudo_payment_id = any(v_pagos_ids));
      if v_g.fudo_revisar then
        update gastos set fudo_revisar = false where id = v_g.id;
      end if;
    else
      -- Pagado en la app: si Fudo bajó el monto por debajo de lo pagado, avisar.
      v_pagado := _gasto_pagado(v_g.id);
      if v_pagado > v_g.monto and not v_g.fudo_revisar then
        update gastos set fudo_revisar = true where id = v_g.id;
        v_revisar := v_revisar + 1;
      end if;
    end if;

    perform gastos_recalcular_estado(v_g.id);
  end loop;

  -- Los que ya no vienen de Fudo (solo si se leyó todo).
  if p_completo then
    for v_g in
      select * from gastos
      where local = p_local and origen = 'fudo' and estado <> 'Anulado' and not (fudo_id = any(v_ids))
      for update
    loop
      if exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app') then
        if not v_g.fudo_revisar then
          update gastos set fudo_revisar = true, fudo_estado = 'NO_FIGURA' where id = v_g.id;
          v_revisar := v_revisar + 1;
        end if;
      else
        update gastos set estado = 'Anulado', fudo_estado = 'NO_FIGURA' where id = v_g.id;
        v_anulados := v_anulados + 1;
      end if;
    end loop;
  end if;

  v_res := jsonb_build_object('leidos', jsonb_array_length(p_items), 'nuevos', v_nuevos, 'cambiados', v_cambiados,
                              'pagos', v_pagos, 'anulados', v_anulados, 'revisar', v_revisar, 'completo', p_completo);
  insert into gastos_fudo_sync (local, origen, ok, resumen, ejecutado_por)
  values (p_local, coalesce(p_origen, 'boton'), true, v_res, auth.uid());
  return v_res;
end;
$function$;


drop function if exists public.gastos_espera_resolver(uuid, text);
drop function if exists public._gastos_fudo_pagos(uuid, jsonb, uuid);
drop function if exists public._fudo_pago_fecha(date, date);
drop function if exists public.fudo_cobros_aviso_visto(uuid[]);
drop function if exists public.periodos_listar();
drop function if exists public.periodos_cerrar(text);
drop function if exists public.periodos_reabrir(text, text);
drop function if exists public._gastos_periodo_controlar();
drop function if exists public._gastos_reparto_periodo();
drop function if exists public._gastos_pagos_espera();
drop function if exists public._periodo_doc_controlar();
drop function if exists public._cheques_periodo_controlar();
drop function if exists public._periodo_abierto(text);
drop function if exists public._periodo_abierto(date);
drop function if exists public._periodo_cerrado(date);
drop function if exists public._periodo_cerrado(text);
drop function if exists public._puede_cerrar_mes();
drop function if exists public._gasto_periodo(text, date);

alter table public.gastos drop column if exists fudo_espera;
alter table public.fudo_cobros_sync drop column if exists meses_cerrados;
alter table public.fudo_cobros_sync drop column if exists aviso_visto_en;
alter table public.fudo_cobros_sync drop column if exists aviso_visto_por;
drop table if exists public.periodos;

delete from supabase_migrations.schema_migrations where version = '20261210200000';
commit;

