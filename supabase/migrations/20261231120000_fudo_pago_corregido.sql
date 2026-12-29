-- Si en Fudo corrigen el importe de un pago que ya se trajo, acá también se corrige.
--
-- Antes se comparaban el id y la fecha de cada pago, no el importe: el sistema se quedaba con el viejo y la
-- deuda y la caja quedaban mal, sin aviso. Vale también para el pago «gasto-<id>», el que se arma cuando Fudo
-- da el gasto por pagado sin el detalle.
--   · _gastos_fudo_pagos corrige pagos.importe y gastos_pagos.monto (el historial guarda los dos valores).
--   · _gastos_fudo_sin_cambios deja de saltear un gasto si cambió el importe de un pago.
-- Un pago de un mes cerrado no se toca: el gasto queda en espera y se corrige al reabrir el mes.
-- Los gastos pagados en la app siguen igual: Fudo no les cambia los pagos.
-- Sin columnas nuevas y sin tocar datos. Reversión: docs/gastos/down/20261231120000_fudo_pago_corregido.sql.
-- Escenarios: docs/gastos/correr-fudo-pago-corregido.sh.

CREATE OR REPLACE FUNCTION public._gastos_fudo_pagos(p_gasto uuid, p_item jsonb, p_cuenta uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      -- No se puede mover desde o hacia un mes cerrado, ni cambiarle el importe: queda pendiente.
      if exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id
                 where a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null
                   and ((p.fecha is distinct from coalesce((v_pago->>'fecha')::date, v_g.fecha)
                         and (v_fecha is null or (p.fecha is distinct from v_fecha and _periodo_cerrado(p.fecha))))
                        or (p.importe <> round((v_pago->>'monto')::numeric, 2) and _periodo_cerrado(p.fecha)))) then
        v_pend := true;
      end if;
      -- Corrige el importe si cambió, también en lo aplicado al gasto. Un pago de un mes cerrado no se toca.
      update pagos p
        set importe = round((v_pago->>'monto')::numeric, 2)
        from gastos_pagos a
        where a.pago_id = p.id and a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null
          and p.importe <> round((v_pago->>'monto')::numeric, 2) and not _periodo_cerrado(p.fecha);
      if found then
        update gastos_pagos a
          set monto = p.importe
          from pagos p
          where p.id = a.pago_id and a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null;
        v_n := v_n + 1;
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
end $function$;

CREATE OR REPLACE FUNCTION public._gastos_fudo_sin_cambios(p_local text, p_items jsonb)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
           coalesce(array_agg(coalesce(p.fudo_payment_id, '-') || ' ' || p.fecha::text || ' ' || trim_scale(p.importe)::text order by p.fudo_payment_id, p.fecha), '{}') as lista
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
          -- Los mismos pagos de Fudo, con la misma fecha y el mismo importe: ni falta, ni sobra, ni cambió ninguno. Uno sin
          -- fecha o sin un monto mayor que cero da '?', que no coincide con nada.
          else it.pagos is not null and pagos.lista = (
            select coalesce(array_agg(coalesce(case when jsonb_typeof(x->'monto') = 'number' and x->'monto' > '0' then (x->>'id') || ' ' || (x->>'fecha') || ' ' || trim_scale(round((x->>'monto')::numeric, 2))::text end, '?')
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

revoke all on function public._gastos_fudo_pagos(uuid, jsonb, uuid) from public, anon, authenticated;
revoke all on function public._gastos_fudo_sin_cambios(text, jsonb) from public, anon, authenticated;
