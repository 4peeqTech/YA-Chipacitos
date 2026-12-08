-- ============================================================================
-- Gastos G1 (2026-12-08): fecha de los pagos de Fudo (A1) y caja YA! FABRICA (A4).
--
-- Fudo manda el paid_at de los pagos de gastos como una fecha a medianoche UTC.
-- La app lo pasaba a hora de Argentina y el pago quedaba un día antes que el
-- gasto (4109 de 4113 pagos en dev). lib/gastos/fudoSync.ts ya lo lee como
-- fecha; acá gastos_fudo_aplicar, además de insertar los pagos que faltan,
-- corrige la fecha de los que ya están. La próxima sincronización arregla lo
-- cargado. Down: docs/gastos/down/20261208120000_gastos_fudo_fecha_pagos.sql
-- (la versión de 20261105120000_gastos_f3_fudo).
-- ============================================================================

create or replace function public.gastos_fudo_aplicar(
  p_local text default null,
  p_items jsonb default '[]'::jsonb,
  p_completo boolean default false,
  p_origen text default 'boton'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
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

    select count(*) into v_app from gastos_pagos where gasto_id = v_g.id and anulado_en is null and origen = 'app';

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
        if not exists (select 1 from gastos_pagos where gasto_id = v_g.id and fudo_payment_id = v_pago->>'id' and anulado_en is null) then
          insert into gastos_pagos (gasto_id, fecha, monto, forma_pago, caja, origen, fudo_payment_id)
          values (v_g.id, coalesce((v_pago->>'fecha')::date, v_g.fecha), round((v_pago->>'monto')::numeric, 2),
                  coalesce(nullif(v_pago->>'forma', ''), 'Fudo'), v_caja, 'fudo', v_pago->>'id');
          v_pagos := v_pagos + 1;
        else
          -- Corrige la fecha si cambió (A1: antes se guardaba un día antes).
          update gastos_pagos
            set fecha = coalesce((v_pago->>'fecha')::date, v_g.fecha)
            where gasto_id = v_g.id and fudo_payment_id = v_pago->>'id' and anulado_en is null
              and fecha is distinct from coalesce((v_pago->>'fecha')::date, v_g.fecha);
          if found then
            v_pagos := v_pagos + 1;
          end if;
        end if;
      end loop;
      update gastos_pagos
        set anulado_en = now(), anulado_motivo = 'Ya no figura en Fudo.'
        where gasto_id = v_g.id and origen = 'fudo' and anulado_en is null and not (fudo_payment_id = any(v_pagos_ids));
      if v_g.fudo_revisar then
        update gastos set fudo_revisar = false where id = v_g.id;
      end if;
    else
      -- Pagado en la app: si Fudo bajó el monto por debajo de lo pagado, avisar.
      select coalesce(sum(monto), 0) into v_pagado from gastos_pagos where gasto_id = v_g.id and anulado_en is null;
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
      if exists (select 1 from gastos_pagos where gasto_id = v_g.id and anulado_en is null and origen = 'app') then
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
$$;


-- ----------------------------------------------------------------------------
-- A4: la caja «Mayorista» es la de la fábrica y se llama «YA! FABRICA».
-- gastos_pagos.caja y fudo_pagos.caja son texto sin FK: se actualizan a mano.
-- ----------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from public.cajas where nombre = 'Mayorista')
     and not exists (select 1 from public.cajas where nombre = 'YA! FABRICA') then
    update public.cajas set nombre = 'YA! FABRICA' where nombre = 'Mayorista';
    update public.gastos_pagos set caja = 'YA! FABRICA' where caja = 'Mayorista';
    update public.fudo_pagos set caja = 'YA! FABRICA' where caja = 'Mayorista';
  end if;
end $$;

update public.locales_config set caja_default = 'YA! FABRICA'
where sucursal = 'YA! FABRICA' and caja_default is null
  and exists (select 1 from public.cajas where nombre = 'YA! FABRICA');
