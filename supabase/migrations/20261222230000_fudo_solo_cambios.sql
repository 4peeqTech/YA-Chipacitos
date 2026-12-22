-- T13: la sincronización de Fudo repasa solo los gastos que cambiaron.
--
-- Antes, cada corrida bloqueaba y escribía todos los gastos históricos del local, aunque vinieran iguales
-- (1.500 gastos: 3 a 5 s; la base corta a los 8). Ahora una consulta compara lo que manda Fudo con lo que
-- hay guardado y saltea los que quedarían exactamente igual. Los demás siguen el camino de siempre.
--
-- No se guarda «cómo vino la última vez»: se compara contra el estado actual, así que lo que se tocó en la
-- app, un mes que se cerró o se reabrió y lo que quedó pendiente se vuelve a procesar solo.
-- Sin columnas nuevas y sin tocar datos. Reversión: docs/gastos/down/20261222230000_fudo_solo_cambios.sql.
-- Escenarios que comparan las dos versiones: docs/gastos/correr-fudo-solo-cambios.sh.

-- Los fudo_id de p_items que gastos_fudo_aplicar dejaría como están. Ante la duda no se incluyen: un dato
-- raro, repetido o con otro formato va por el camino de siempre. Por eso se compara como texto, sin
-- convertir: acá no puede saltar un error que antes no saltaba.
-- SI SE CAMBIA gastos_fudo_aplicar, _gastos_fudo_pagos, gastos_recalcular_estado o un trigger de gastos que
-- corra al sincronizar, revisar estas condiciones.
create or replace function public._gastos_fudo_sin_cambios(p_local text, p_items jsonb)
 returns text[]
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with items as materialized (
    select i, i->>'fudo_id' as fudo_id, count(*) over (partition by i->>'fudo_id') as veces,
           case when jsonb_typeof(i->'pagos') = 'array' then i->'pagos' end as pagos
    from jsonb_array_elements(p_items) i
  ), cerrados as materialized (
    select periodo from periodos where estado = 'cerrado'
  )
  select coalesce(array_agg(it.fudo_id), '{}')
  from items it
  join gastos g on g.local = p_local and g.fudo_id = it.fudo_id
  left join plan_cuentas pc on pc.codigo = g.cuenta
  -- Lo pagado y los pagos vigentes, como los ven _gasto_pagado y _gastos_fudo_pagos.
  cross join lateral (
    select coalesce(sum(a.monto), 0) * case when g.comprobante_tipo = 'NC' then -1 else 1 end as pagado,
           count(*) filter (where p.origen = 'app') as de_app,
           coalesce(array_agg(coalesce(p.fudo_payment_id, '-') || ' ' || p.fecha::text order by p.fudo_payment_id, p.fecha), '{}') as lista
    from gastos_pagos a join pagos p on p.id = a.pago_id
    where a.gasto_id = g.id and p.anulado_en is null
  ) pagos
  where it.veces = 1
    -- Nada pendiente de una corrida anterior.
    and not g.en_espera and g.fudo_espera is null and not g.fudo_revisar
    -- Fudo dice lo mismo.
    and it.i->'monto' = to_jsonb(g.monto) and g.monto > 0
    and it.i->>'fecha' = g.fecha::text
    and g.fudo_descripcion is not distinct from nullif(btrim(it.i->>'descripcion'), '')
    and g.fudo_categoria is not distinct from nullif(btrim(it.i->>'categoria'), '')
    and g.fudo_proveedor is not distinct from nullif(btrim(it.i->>'proveedor'), '')
    and g.fudo_estado is not distinct from it.i->>'estado'
    and case it.i->'cancelado'
      -- Cancelado: ya está anulado y no tiene pagos hechos en la app.
      when 'true' then g.estado = 'Anulado' and pagos.de_app = 0
      when 'false' then
        g.estado = case when pagos.pagado >= g.monto then 'Pagado' when pagos.pagado > 0 then 'Parcial' else 'Pendiente de pago' end
        and case when pagos.de_app > 0
          -- Pagado en la app: solo se avisa si Fudo bajó el monto por debajo de lo pagado.
          then pagos.pagado <= g.monto
          -- Los mismos pagos de Fudo, con la misma fecha: ni falta, ni sobra, ni se corrió ninguno. Uno sin
          -- fecha o sin un monto mayor que cero da '?', que no coincide con nada.
          else it.pagos is not null and pagos.lista = (
            select coalesce(array_agg(coalesce(case when jsonb_typeof(x->'monto') = 'number' and x->'monto' > '0' then (x->>'id') || ' ' || (x->>'fecha') end, '?')
                                      order by x->>'id', x->>'fecha'), '{}')
            from jsonb_array_elements(it.pagos) x)
        end
      else false
    end
    -- En un mes abierto, cada corrida también completa o corrige esto (vencimiento de Fudo y triggers de gastos).
    and (_gasto_periodo(g.periodo, g.fecha) in (select periodo from cerrados)
      or (not g.revisar_cuenta
        and (g.fecha_vencimiento is not null or it.i->>'vencimiento' is null)
        and g.rubro is not distinct from pc.rubro_gasto and g.categoria is not distinct from pc.categoria_gasto
        and (g.cuenta is not null or not g.cuenta_automatica)
        and not exists (
          select 1 from gastos_vencimientos v
          where v.gasto_id = g.id
            and (v.importe <> g.monto
                 or v.fecha is distinct from case when g.comprobante_tipo = 'NC' then g.fecha else g.fecha_vencimiento end)
            and not exists (select 1 from gastos_vencimientos o where o.gasto_id = g.id and o.id <> v.id))));
$function$;

revoke all on function public._gastos_fudo_sin_cambios(text, jsonb) from public, anon, authenticated;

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
