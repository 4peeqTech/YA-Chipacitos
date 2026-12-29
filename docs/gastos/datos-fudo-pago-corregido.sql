-- Los gastos de Fudo que ya están en la base, contra la función de antes (_gastos_fudo_sin_cambios_vieja):
-- se tienen que saltear los mismos y la sincronización no tiene que cambiar nada.
-- La lista se arma con lo guardado (no se consulta Fudo). La corre correr-fudo-pago-corregido.sh y se descarta.
do $$
declare v_l record; v_items jsonb; v_viejos text[]; v_nuevos text[]; v_res jsonb; v_antes text; v_despues text; v_hist bigint; t timestamptz; v_ms_v int; v_ms_n int; v_ms_s int;
begin
  perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
  for v_l in select local, count(*) n from gastos where origen = 'fudo' group by 1 order by 1 loop
    select jsonb_agg(jsonb_build_object('fudo_id', g.fudo_id, 'fecha', g.fecha, 'monto', g.monto, 'descripcion', g.fudo_descripcion,
        'categoria', g.fudo_categoria, 'proveedor', g.fudo_proveedor, 'estado', g.fudo_estado, 'cancelado', g.estado = 'Anulado',
        'vencimiento', g.fecha_vencimiento, 'forma', g.forma_pago, 'pagos', coalesce(p.lista, '[]')))
      into v_items
      from gastos g left join lateral (
        select jsonb_agg(jsonb_build_object('id', p.fudo_payment_id, 'fecha', p.fecha, 'monto', p.importe, 'forma', p.forma_pago)) lista
        from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = g.id and p.origen = 'fudo' and p.anulado_en is null) p on true
      where g.local = v_l.local and g.origen = 'fudo';
    -- Una primera pasada sin medir, para que las dos lean de memoria.
    perform _gastos_fudo_sin_cambios_vieja(v_l.local, v_items);
    t := clock_timestamp(); v_viejos := _gastos_fudo_sin_cambios_vieja(v_l.local, v_items); v_ms_v := extract(epoch from clock_timestamp() - t) * 1000;
    t := clock_timestamp(); v_nuevos := _gastos_fudo_sin_cambios(v_l.local, v_items); v_ms_n := extract(epoch from clock_timestamp() - t) * 1000;
    select coalesce(max(id), 0) into v_hist from historial_cambios;
    select md5(coalesce(string_agg(md5((to_jsonb(g) - 'fudo_sincronizado_en')::text), '' order by g.id), '')) || md5(coalesce((select string_agg(md5(to_jsonb(p)::text || to_jsonb(a)::text), '' order by a.id)
        from gastos_pagos a join pagos p on p.id = a.pago_id join gastos x on x.id = a.gasto_id where x.local = v_l.local), ''))
      into v_antes from gastos g where g.local = v_l.local;
    t := clock_timestamp(); v_res := gastos_fudo_aplicar(v_l.local, v_items, true, 'script'); v_ms_s := extract(epoch from clock_timestamp() - t) * 1000;
    select md5(coalesce(string_agg(md5((to_jsonb(g) - 'fudo_sincronizado_en')::text), '' order by g.id), '')) || md5(coalesce((select string_agg(md5(to_jsonb(p)::text || to_jsonb(a)::text), '' order by a.id)
        from gastos_pagos a join pagos p on p.id = a.pago_id join gastos x on x.id = a.gasto_id where x.local = v_l.local), ''))
      into v_despues from gastos g where g.local = v_l.local;
    insert into _r (caso, ok, detalle) values ('datos: ' || v_l.local,
      (select array_agg(x order by x) from unnest(v_viejos) x) is not distinct from (select array_agg(x order by x) from unnest(v_nuevos) x)
        and v_antes = v_despues and not exists (select 1 from historial_cambios where id > v_hist),
      format('%s gastos, salteados antes %s y ahora %s; comparar %s ms y %s ms; sincronizar %s ms; cambiados %s, pagos %s, en espera %s%s', v_l.n, cardinality(v_viejos),
        cardinality(v_nuevos), v_ms_v, v_ms_n, v_ms_s, v_res->>'cambiados', v_res->>'pagos', v_res->>'en_espera', case when v_antes <> v_despues then '; CAMBIÓ ALGO' else '' end));
  end loop;
end $$;
