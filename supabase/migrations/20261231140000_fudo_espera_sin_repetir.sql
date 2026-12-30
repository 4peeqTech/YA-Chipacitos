-- Un cambio de Fudo en espera ya no repite el historial en cada sincronización.
--
-- gastos_fudo_aplicar borraba fudo_espera y, si el pago seguía esperando por un mes cerrado, volvía a poner lo mismo:
-- dos líneas de historial por corrida sin que nada cambiara. Pasaba con el gasto de un mes abierto y el pago en uno
-- cerrado, y con el gasto de un mes cerrado cuando lo único distinto es un pago. Ahora se decide al final y se escribe
-- una vez. Los montos, los pagos y los conteos quedan igual. Solo cambia esta función; no toca datos.
-- Reversión: docs/gastos/down/20261231140000_fudo_espera_sin_repetir.sql. Escenarios: docs/gastos/correr-fudo-pago-corregido.sh.

CREATE OR REPLACE FUNCTION public.gastos_fudo_aplicar(p_local text DEFAULT NULL::text, p_items jsonb DEFAULT '[]'::jsonb, p_completo boolean DEFAULT false, p_origen text DEFAULT 'boton'::text)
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
  v_iguales   text[] := '{}';
  v_app       int;
  v_pagado    numeric;
  v_monto     numeric;
  v_fecha     date;
  v_cancelado boolean;
  v_espera    boolean;
  v_difiere   boolean;
  v_pendiente boolean;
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

  -- Todos los que vinieron, también los que se saltean: con estos se decide cuáles dejaron de venir.
  select coalesce(array_agg(i->>'fudo_id'), '{}') into v_ids
    from jsonb_array_elements(p_items) i where nullif(i->>'fudo_id', '') is not null;
  -- T13: los que quedarían exactamente igual no se repasan.
  v_iguales := _gastos_fudo_sin_cambios(p_local, p_items);

  for v_it in
    select i from jsonb_array_elements(p_items) i
    where nullif(i->>'fudo_id', '') is not null and not (i->>'fudo_id' = any(v_iguales))
  loop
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
      v_pendiente := v_difiere;
      -- Los pagos sí: se pueden registrar con fecha de un mes abierto.
      if not v_cancelado and v_g.estado <> 'Anulado' then
        select count(*) into v_app from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app';
        if v_app = 0 then
          v_pagos_res := _gastos_fudo_pagos(v_g.id, v_it, v_cuenta);
          v_pagos := v_pagos + (v_pagos_res->>'pagos')::int;
          v_pendiente := v_difiere or (v_pagos_res->>'pendiente')::boolean;
        end if;
      end if;
      -- Lo que espera se escribe una sola vez, ya sabiendo si espera: si es lo mismo de antes, el historial no suma nada.
      update gastos set fudo_sincronizado_en = now(), fudo_espera = case when v_pendiente then v_it end
        where id = v_g.id;
      if v_pendiente then v_en_espera := v_en_espera + 1; end if;
      if not v_cancelado and v_g.estado <> 'Anulado' then
        perform gastos_recalcular_estado(v_g.id);
      end if;
      continue;

    else
      -- Al revés: el gasto es de un mes abierto, pero en Fudo también cambió, borraron o reemplazaron un pago suyo que
      -- no se puede tocar por un mes cerrado. El monto espera con el pago; lo demás del gasto se actualiza.
      if v_monto > 0 and v_g.monto <> v_monto and not v_cancelado
         and (_gastos_fudo_reemplazo(v_g.id, v_it)
              or exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id
                         where a.gasto_id = v_g.id and p.origen = 'fudo' and p.anulado_en is null and _periodo_cerrado(p.fecha)
                           and not exists (select 1 from jsonb_array_elements(coalesce(v_it->'pagos', '[]'::jsonb)) x
                                           where x->>'id' = p.fudo_payment_id and round((x->>'monto')::numeric, 2) = p.importe)))
         -- Con un pago de la app, Fudo no toca los pagos: el monto se actualiza como siempre.
         and not exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id
                         where a.gasto_id = v_g.id and p.origen = 'app' and p.anulado_en is null) then
        v_monto := v_g.monto;
      end if;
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
            -- (fudo_espera se decide más abajo, cuando ya se sabe si los pagos esperan)
            -- El vencimiento de Fudo entra solo si en la app no se cargó uno.
            fecha_vencimiento = coalesce(fecha_vencimiento, (v_it->>'vencimiento')::date)
        where id = v_g.id
        returning * into v_g;
    end if;

    select count(*) into v_app from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app';

    if v_cancelado then
      update gastos set fudo_espera = null where id = v_g.id and fudo_espera is not null;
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

    v_pendiente := false;
    if v_app = 0 then
      -- Los pagos de Fudo que faltan, y se anulan los que ya no vienen.
      v_pagos_res := _gastos_fudo_pagos(v_g.id, v_it, v_cuenta);
      v_pagos := v_pagos + (v_pagos_res->>'pagos')::int;
      v_pendiente := (v_pagos_res->>'pendiente')::boolean;
      if v_pendiente then v_en_espera := v_en_espera + 1; end if;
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
    -- Una sola escritura, y solo si cambió: borrarla y volver a ponerla sumaba dos líneas al historial en cada corrida.
    update gastos set fudo_espera = case when v_pendiente then v_it end
      where id = v_g.id and fudo_espera is distinct from case when v_pendiente then v_it end;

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
