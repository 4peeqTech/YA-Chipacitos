-- G9 · ajustes del code review (QA del 10-12).
--   · Cerrar un mes y un pago en curso: el control toma un lock compartido del
--     mes (periodos_cerrar/reabrir toman el exclusivo), así un pago que empezó
--     antes del cierre termina primero o ve el mes cerrado.
--   · Un gasto en espera solo va a su mes o a uno posterior (antes, sus pagos
--     de Fudo no se podían crear nunca).
--   · Fudo solo conserva la fecha de los gastos que vinieron de espera (fecha =
--     día 1 del período elegido); en el resto, la fecha de Fudo se aplica.
--   · Un pago de Fudo que se mueve desde o hacia un mes cerrado queda marcado.
--   · gastos_resumen separa los en espera de los cambios pendientes; la lista
--     de meses cuenta un cambio en el mes de la fecha nueva también.
--   · _gasto_periodo pasa a stable (to_char no es immutable).


create or replace function public._gasto_periodo(p_periodo text, p_fecha date)
returns text language sql stable as $$
  select coalesce(nullif(btrim(p_periodo), ''), to_char(p_fecha, 'YYYY-MM'));
$$;

create or replace function public._periodo_abierto(p_periodo text)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if p_periodo is null then
    return;
  end if;
  -- El mismo lock que periodos_cerrar/reabrir, compartido: un cierre espera a lo que está en curso.
  perform pg_advisory_xact_lock_shared(hashtext('periodos:' || p_periodo));
  if _periodo_cerrado(p_periodo) then
    raise exception 'El mes % está cerrado: para cambiar algo de ese mes hay que reabrirlo en Gastos › Cerrar mes.', p_periodo
      using errcode = 'P0001', hint = 'mes_cerrado';
  end if;
end $$;

create or replace function public._periodo_abierto(p_fecha date)
returns void language sql volatile security definer set search_path = public as $$
  select _periodo_abierto(to_char(p_fecha, 'YYYY-MM'));
$$;

create or replace function public._gastos_fudo_pagos(p_gasto uuid, p_item jsonb, p_cuenta uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_g      gastos%rowtype;
  v_pago   jsonb;
  v_ids    text[] := '{}';
  v_fecha  date;
  v_inicio date;
  v_n      int := 0;
  v_pend   boolean := false;
begin
  select * into v_g from gastos where id = p_gasto;
  v_inicio := (_gasto_periodo(v_g.periodo, v_g.fecha) || '-01')::date;

  for v_pago in select * from jsonb_array_elements(coalesce(p_item->'pagos', '[]'::jsonb)) loop
    continue when nullif(v_pago->>'id', '') is null or coalesce((v_pago->>'monto')::numeric, 0) <= 0;
    v_ids := v_ids || (v_pago->>'id');
    v_fecha := _fudo_pago_fecha(coalesce((v_pago->>'fecha')::date, v_g.fecha), v_inicio);
    if not exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id
                   where a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null) then
      if v_fecha is null then
        v_pend := true;
        continue;
      end if;
      perform _pago_crear(v_fecha, v_g.proveedor_id, coalesce(nullif(v_pago->>'forma', ''), 'Fudo'), p_cuenta,
              round((v_pago->>'monto')::numeric, 2), null, 'fudo', v_pago->>'id', v_g.id, round((v_pago->>'monto')::numeric, 2));
      v_n := v_n + 1;
    else
      -- No se puede mover desde o hacia un mes cerrado: queda pendiente.
      if exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id
                 where a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null
                   and p.fecha is distinct from coalesce((v_pago->>'fecha')::date, v_g.fecha)
                   and (v_fecha is null or (p.fecha is distinct from v_fecha and _periodo_cerrado(p.fecha)))) then
        v_pend := true;
      end if;
      continue when v_fecha is null;
      -- Corrige la fecha si cambió (A1), solo entre meses abiertos.
      update pagos p
        set fecha = v_fecha
        from gastos_pagos a
        where a.pago_id = p.id and a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null
          and p.fecha is distinct from v_fecha and not _periodo_cerrado(p.fecha);
      if found then
        v_n := v_n + 1;
      end if;
    end if;
  end loop;

  if exists (select 1 from pagos p join gastos_pagos a on a.pago_id = p.id
             where a.gasto_id = v_g.id and p.origen = 'fudo' and p.anulado_en is null
               and not (p.fudo_payment_id = any(v_ids)) and _periodo_cerrado(p.fecha)) then
    v_pend := true;
  end if;
  update pagos p
    set anulado_en = now(), anulado_motivo = 'Ya no figura en Fudo.'
    from gastos_pagos a
    where a.pago_id = p.id and a.gasto_id = v_g.id and p.origen = 'fudo' and p.anulado_en is null
      and not (p.fudo_payment_id = any(v_ids)) and not _periodo_cerrado(p.fecha);
  return jsonb_build_object('pagos', v_n, 'pendiente', v_pend);
end $$;

create or replace function public.gastos_fudo_aplicar(p_local text DEFAULT NULL::text, p_items jsonb DEFAULT '[]'::jsonb, p_completo boolean DEFAULT false, p_origen text DEFAULT 'boton'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caja      text;
  v_cuenta    uuid;
  v_it        jsonb;
  v_g         gastos%rowtype;
  v_ids       text[] := '{}';
  v_app       int;
  v_pagado    numeric;
  v_monto     numeric;
  v_fecha     date;
  v_cancelado boolean;
  v_espera    boolean;
  v_difiere   boolean;
  v_pagos_res jsonb;
  v_nuevos    int := 0;
  v_cambiados int := 0;
  v_pagos     int := 0;
  v_anulados  int := 0;
  v_revisar   int := 0;
  v_en_espera int := 0;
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
  v_cuenta := _cuenta_por_nombre(v_caja);

  -- Una sincronización por sucursal a la vez.
  perform pg_advisory_xact_lock(hashtext('gastos_fudo:' || p_local));

  for v_it in select * from jsonb_array_elements(p_items) loop
    continue when nullif(v_it->>'fudo_id', '') is null;
    v_ids := v_ids || (v_it->>'fudo_id');
    v_monto := round(coalesce((v_it->>'monto')::numeric, 0), 2);
    v_fecha := coalesce((v_it->>'fecha')::date, current_date);
    v_cancelado := coalesce((v_it->>'cancelado')::boolean, false);

    select * into v_g from gastos where local = p_local and fudo_id = v_it->>'fudo_id' for update;

    if not found then
      -- Uno cancelado que la app nunca vio no se trae.
      continue when v_cancelado or v_monto <= 0;
      -- G9: de un mes cerrado entra en espera (no suma) y sus pagos esperan con él.
      v_espera := _periodo_cerrado(v_fecha);
      insert into gastos (fecha, local, monto, forma_pago, estado, origen, fudo_id, fudo_descripcion, fudo_categoria,
                          fudo_proveedor, fudo_estado, fudo_sincronizado_en, fecha_vencimiento, en_espera, fudo_espera)
      values (v_fecha, p_local, v_monto, coalesce(nullif(v_it->>'forma', ''), 'Cta. Cte.'), 'Pendiente de pago', 'fudo',
              v_it->>'fudo_id', nullif(btrim(v_it->>'descripcion'), ''), nullif(btrim(v_it->>'categoria'), ''),
              nullif(btrim(v_it->>'proveedor'), ''), v_it->>'estado', now(), (v_it->>'vencimiento')::date,
              v_espera, case when v_espera then v_it end)
      returning * into v_g;
      v_nuevos := v_nuevos + 1;
      if v_espera then
        v_en_espera := v_en_espera + 1;
        continue;
      end if;

    elsif v_g.en_espera then
      -- G9: todavía no se eligió el mes. Se actualiza con lo que dice Fudo (no
      -- suma en ningún lado); si su mes ya está abierto, sale de espera solo.
      if v_cancelado then
        update gastos set estado = 'Anulado', fudo_estado = v_it->>'estado', fudo_sincronizado_en = now(), fudo_espera = null
          where id = v_g.id and estado <> 'Anulado';
        if found then v_anulados := v_anulados + 1; end if;
        continue;
      end if;
      v_espera := _periodo_cerrado(_gasto_periodo(v_g.periodo, v_fecha));
      update gastos
        set monto = case when v_monto > 0 then v_monto else monto end,
            fecha = v_fecha,
            estado = case when estado = 'Anulado' then 'Pendiente de pago' else estado end,
            fudo_descripcion = nullif(btrim(v_it->>'descripcion'), ''),
            fudo_categoria = nullif(btrim(v_it->>'categoria'), ''),
            fudo_proveedor = nullif(btrim(v_it->>'proveedor'), ''),
            fudo_estado = v_it->>'estado',
            fudo_sincronizado_en = now(),
            fecha_vencimiento = coalesce(fecha_vencimiento, (v_it->>'vencimiento')::date),
            en_espera = v_espera,
            fudo_espera = case when v_espera then v_it end
        where id = v_g.id
        returning * into v_g;
      if v_espera then
        v_en_espera := v_en_espera + 1;
        continue;
      end if;
      v_cambiados := v_cambiados + 1;

    elsif _periodo_cerrado(_gasto_periodo(v_g.periodo, v_g.fecha))
          or _periodo_cerrado(_gasto_periodo(v_g.periodo, v_fecha)) then
      -- G9: gasto de un mes cerrado. No se cambia: lo distinto queda en
      -- fudo_espera y se aplica cuando el mes se reabre.
      v_difiere := (v_monto > 0 and v_g.monto is distinct from v_monto)
                   or (v_g.periodo is null and v_g.fecha is distinct from v_fecha)
                   or v_g.fudo_descripcion is distinct from nullif(btrim(v_it->>'descripcion'), '')
                   or v_g.fudo_categoria is distinct from nullif(btrim(v_it->>'categoria'), '')
                   or v_g.fudo_proveedor is distinct from nullif(btrim(v_it->>'proveedor'), '')
                   or (v_cancelado and v_g.estado <> 'Anulado')
                   or (not v_cancelado and v_g.estado = 'Anulado' and v_g.anulado_en is null);
      update gastos set fudo_sincronizado_en = now(), fudo_espera = case when v_difiere then v_it end
        where id = v_g.id
        returning * into v_g;
      if v_difiere then v_en_espera := v_en_espera + 1; end if;
      continue when v_cancelado or v_g.estado = 'Anulado';
      -- Los pagos sí: se pueden registrar con fecha de un mes abierto.
      select count(*) into v_app from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app';
      if v_app = 0 then
        v_pagos_res := _gastos_fudo_pagos(v_g.id, v_it, v_cuenta);
        v_pagos := v_pagos + (v_pagos_res->>'pagos')::int;
        if (v_pagos_res->>'pendiente')::boolean and not v_difiere then
          update gastos set fudo_espera = v_it where id = v_g.id;
          v_en_espera := v_en_espera + 1;
        end if;
      end if;
      perform gastos_recalcular_estado(v_g.id);
      continue;

    else
      if v_g.monto is distinct from v_monto
         or (v_g.fecha is distinct from v_fecha and not (v_g.periodo is not null and v_g.periodo <> to_char(v_fecha, 'YYYY-MM') and v_g.fecha = (v_g.periodo || '-01')::date))
         or v_g.fudo_descripcion is distinct from nullif(btrim(v_it->>'descripcion'), '')
         or v_g.fudo_categoria is distinct from nullif(btrim(v_it->>'categoria'), '')
         or v_g.fudo_proveedor is distinct from nullif(btrim(v_it->>'proveedor'), '')
         or v_g.fudo_estado is distinct from v_it->>'estado' then
        v_cambiados := v_cambiados + 1;
      end if;
      update gastos
        set monto = case when v_monto > 0 then v_monto else monto end,
            -- G9: si se eligió otro mes (gasto que estuvo en espera), la fecha queda la del mes elegido.
            -- (su fecha es el día 1 del período y Fudo trae otro mes).
            fecha = case when (periodo is not null and periodo <> to_char(v_fecha, 'YYYY-MM') and fecha = (periodo || '-01')::date) then fecha else v_fecha end,
            fudo_descripcion = nullif(btrim(v_it->>'descripcion'), ''),
            fudo_categoria = nullif(btrim(v_it->>'categoria'), ''),
            fudo_proveedor = nullif(btrim(v_it->>'proveedor'), ''),
            fudo_estado = v_it->>'estado',
            fudo_sincronizado_en = now(),
            fudo_espera = null,
            -- El vencimiento de Fudo entra solo si en la app no se cargó uno.
            fecha_vencimiento = coalesce(fecha_vencimiento, (v_it->>'vencimiento')::date)
        where id = v_g.id
        returning * into v_g;
    end if;

    select count(*) into v_app from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app';

    if v_cancelado then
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
      v_pagos_res := _gastos_fudo_pagos(v_g.id, v_it, v_cuenta);
      v_pagos := v_pagos + (v_pagos_res->>'pagos')::int;
      if (v_pagos_res->>'pendiente')::boolean then
        update gastos set fudo_espera = v_it where id = v_g.id;
        v_en_espera := v_en_espera + 1;
      end if;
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
      if v_g.en_espera then
        update gastos set estado = 'Anulado', fudo_estado = 'NO_FIGURA', fudo_espera = null where id = v_g.id;
        v_anulados := v_anulados + 1;
      elsif _periodo_cerrado(_gasto_periodo(v_g.periodo, v_g.fecha)) then
        -- G9: de un mes cerrado: queda pendiente hasta que se reabra.
        if v_g.fudo_espera is null then
          update gastos set fudo_espera = jsonb_build_object('fudo_id', v_g.fudo_id, 'no_figura', true) where id = v_g.id;
          v_en_espera := v_en_espera + 1;
        end if;
      elsif exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app') then
        if not v_g.fudo_revisar then
          update gastos set fudo_revisar = true, fudo_estado = 'NO_FIGURA' where id = v_g.id;
          v_revisar := v_revisar + 1;
        end if;
      else
        update gastos set estado = 'Anulado', fudo_estado = 'NO_FIGURA', fudo_espera = null where id = v_g.id;
        v_anulados := v_anulados + 1;
      end if;
    end loop;
  end if;

  v_res := jsonb_build_object('leidos', jsonb_array_length(p_items), 'nuevos', v_nuevos, 'cambiados', v_cambiados,
                              'pagos', v_pagos, 'anulados', v_anulados, 'revisar', v_revisar, 'en_espera', v_en_espera,
                              'completo', p_completo);
  insert into gastos_fudo_sync (local, origen, ok, resumen, ejecutado_por)
  values (p_local, coalesce(p_origen, 'boton'), true, v_res, auth.uid());
  return v_res;
end;
$function$;

create or replace function public.gastos_espera_resolver(p_id uuid, p_periodo text)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_g     gastos%rowtype;
  v_per   text := nullif(btrim(coalesce(p_periodo, '')), '');
  v_item  jsonb;
  v_caja  text;
  v_res   jsonb;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede cargar gastos.';
  end if;
  if v_per is null or v_per !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'Elegí el mes al que va el gasto.';
  end if;
  select * into v_g from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Recargá la página.';
  end if;
  if not v_g.en_espera or v_g.estado = 'Anulado' then
    raise exception 'Este gasto ya no está en espera. Recargá la página.';
  end if;
  if v_per < to_char(v_g.fecha, 'YYYY-MM') then
    raise exception 'Un gasto en espera va a su mes (%) o a uno posterior.', to_char(v_g.fecha, 'YYYY-MM');
  end if;
  perform _periodo_abierto(v_per);
  if v_per > to_char(_hoy_ar(), 'YYYY-MM') then
    raise exception 'Elegí un mes que ya empezó.';
  end if;

  v_item := v_g.fudo_espera;
  perform _motivo('Gasto de Fudo en espera: va a ' || v_per || '.');
  update gastos
    set periodo = v_per,
        fecha = case when to_char(fecha, 'YYYY-MM') = v_per then fecha else (v_per || '-01')::date end,
        observaciones = case when to_char(fecha, 'YYYY-MM') = v_per then observaciones
                             else concat_ws(E'\n', nullif(btrim(observaciones), ''),
                                            'Fecha en Fudo: ' || to_char(fecha, 'DD/MM/YYYY') || ' (ese mes estaba cerrado).') end,
        en_espera = false,
        fudo_espera = null
    where id = p_id
    returning * into v_g;

  select caja_default into v_caja from locales_config where sucursal = v_g.local;
  v_res := _gastos_fudo_pagos(p_id, coalesce(v_item, '{}'::jsonb), _cuenta_por_nombre(v_caja));
  if (v_res->>'pendiente')::boolean then
    update gastos set fudo_espera = v_item where id = p_id;
  end if;
  perform gastos_recalcular_estado(p_id);
  perform _motivo(null);
  return v_res || jsonb_build_object('periodo', v_per);
end $$;

create or replace function public.periodos_listar()
returns table (periodo text, estado text, cerrado_por_nombre text, cerrado_en timestamptz,
               reabierto_por_nombre text, reabierto_en timestamptz, motivo text,
               en_espera integer, cambios_fudo integer, sin_cuenta integer, gastos integer)
language plpgsql stable security definer set search_path = public as $$
declare
  v_hoy date := _hoy_ar();
begin
  if not (_puede_cerrar_mes() or es_admin()) then
    raise exception 'No tenés permiso para ver los meses cerrados.';
  end if;
  return query
  with meses as (
    select to_char(m, 'YYYY-MM') as periodo
    from generate_series(date_trunc('month', v_hoy) - interval '11 months', date_trunc('month', v_hoy), interval '1 month') m
    union
    select p.periodo from periodos p
  )
  select m.periodo,
         coalesce(p.estado, 'abierto'),
         pc.nombre, p.cerrado_en, pr.nombre, p.reabierto_en, p.motivo,
         (select count(*)::int from gastos g
           where g.en_espera and g.estado <> 'Anulado' and to_char(g.fecha, 'YYYY-MM') = m.periodo),
         (select count(*)::int from gastos g
           where not g.en_espera and g.fudo_espera is not null
             and (_gasto_periodo(g.periodo, g.fecha) = m.periodo or left(g.fudo_espera->>'fecha', 7) = m.periodo)),
         (select count(*)::int from gastos g
           where not g.en_espera and g.estado <> 'Anulado' and g.cuenta is null and _gasto_periodo(g.periodo, g.fecha) = m.periodo),
         (select count(*)::int from gastos g
           where not g.en_espera and g.estado <> 'Anulado' and _gasto_periodo(g.periodo, g.fecha) = m.periodo)
  from meses m
  left join periodos p on p.periodo = m.periodo
  left join profiles pc on pc.id = p.cerrado_por
  left join profiles pr on pr.id = p.reabierto_por
  order by m.periodo desc;
end $$;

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
