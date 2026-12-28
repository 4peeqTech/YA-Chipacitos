-- Escenarios de R1: proveedores de Fudo (20261228120000). Todo en una transacción que se descarta.
-- Lo corre docs/gastos/correr-fudo-proveedores.sh, que arma: _antes (huellas), la migración (o nada, con
-- --aplicada) y este archivo. Usuarios: qa-tesoreria 77753cb5 (rol de Ceci), qa-gerencia-directiva 77e9f130
-- (ve Gastos, no clasifica), qa-fabrica b716e74f (sin Gastos).
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r, _antes to authenticated;
grant usage on sequence _r_n_seq to authenticated;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
end $$;
-- El mensaje de error de una orden, o null si anduvo.
create function pg_temp.falla(p text) returns text language plpgsql as $$
begin execute p; return null; exception when others then return sqlerrm; end $$;

do $$
declare
  v_mont   uuid := (select id from proveedores where nombre = 'MONTECARLO');
  v_meso   uuid := (select id from proveedores where nombre = 'Meso');
  v_local  text := (select sucursal from locales_config where tiene_fudo order by 1 limit 1);
  v_cuenta uuid := (select id from cajas where tipo = 'banco' and activo limit 1);
  v_a uuid; v_b uuid; v_c uuid; v_d uuid; v_n int; v_txt text; v_res jsonb; v_items jsonb; v_h text;
begin
  -- Lo que dejó la migración.
  insert into _r (caso, ok, detalle) select '01 Los que se llaman igual quedan vinculados',
    count(*) >= 7, count(*)::text from gastos_fudo_proveedores where proveedor_id is not null;
  insert into _r (caso, ok, detalle) select '02 Cada gasto de Fudo tiene el proveedor de su vínculo', count(*) = 0, count(*)::text
    from gastos g left join gastos_fudo_proveedores v on v.etiqueta = _gastos_fudo_etiqueta(null, g.fudo_proveedor)
    where g.origen = 'fudo' and g.proveedor_id is distinct from v.proveedor_id;
  insert into _r (caso, ok, detalle) select '03 Nada más cambió en gastos, pagos ni vencimientos', a.gastos = b.gastos and a.pagos = b.pagos and a.venc = b.venc, null
    from _antes a, (select
      (select md5(string_agg((to_jsonb(g) - 'proveedor_id')::text, '' order by id)) from gastos g) as gastos,
      (select md5(string_agg(to_jsonb(p)::text, '' order by id)) from pagos p) as pagos,
      (select md5(string_agg(to_jsonb(v)::text, '' order by id)) from gastos_vencimientos v) as venc) b;

  -- Datos propios, por el mismo camino que la sincronización.
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  select jsonb_agg(jsonb_build_object('fudo_id', 'qa-r1-' || i, 'monto', 100 * i, 'fecha', current_date, 'descripcion', 'QA R1',
      'categoria', null, 'proveedor', p, 'estado', 'PENDING', 'cancelado', false, 'pagos', '[]'::jsonb, 'vencimiento', null, 'forma', 'Cta. Cte.'))
    into v_items from unnest(array['Montecarlo', '  MONTECARLO ', 'QA Sin vincular', 'QA Sin vincular', 'Cadeteria Interna']) with ordinality t(p, i);
  v_res := gastos_fudo_aplicar(v_local, v_items, false, 'boton');
  select id into v_a from gastos where fudo_id = 'qa-r1-1'; select id into v_b from gastos where fudo_id = 'qa-r1-2';
  select id into v_c from gastos where fudo_id = 'qa-r1-3'; select id into v_d from gastos where fudo_id = 'qa-r1-4';
  insert into _r (caso, ok, detalle) select '04 Los que llegan toman el proveedor (mayúsculas y espacios dan igual)',
    count(*) = 2, count(*)::text from gastos where id in (v_a, v_b) and proveedor_id = v_mont;
  insert into _r (caso, ok, detalle) select '05 Sin vincular o «no es proveedor»: queda sin proveedor',
    count(*) = 3, count(*)::text from gastos where fudo_id in ('qa-r1-3', 'qa-r1-4', 'qa-r1-5') and proveedor_id is null;
  insert into _r (caso, ok, detalle) select '06 Volver a sincronizar lo mismo no toca nada',
    cardinality(_gastos_fudo_sin_cambios(v_local, v_items)) = 5, cardinality(_gastos_fudo_sin_cambios(v_local, v_items))::text;

  -- La lista y el vínculo, con el rol de Ceci.
  perform pg_temp.como('77753cb5-e303-4dbe-96c5-77e9b136798a');
  insert into _r (caso, ok, detalle) select '07 La lista muestra el nombre sin vincular con sus impagos',
    count(*) = 1 and max(impagos) = 2, max(impagos)::text from gastos_fudo_proveedores_lista() where etiqueta = 'qa sin vincular' and proveedor_id is null;
  v_txt := pg_temp.falla(format('select pagos_registrar(%L, %L)',
    jsonb_build_object('fecha', current_date, 'forma', 'Transferencia', 'cuenta_id', v_cuenta, 'importe', 700),
    jsonb_build_array(jsonb_build_object('gasto_id', v_c, 'importe', 300), jsonb_build_object('gasto_id', v_d, 'importe', 400))));
  insert into _r (caso, ok, detalle) values ('08 Dos sin proveedor siguen sin poder pagarse juntos', v_txt like '%mismo proveedor%', v_txt);
  v_n := gastos_fudo_proveedor_guardar('QA sin vincular', v_meso);
  insert into _r (caso, ok, detalle) select '09 Vincular completa los que ya estaban', v_n = 2 and count(*) = 2, v_n::text
    from gastos where id in (v_c, v_d) and proveedor_id = v_meso;
  v_n := gastos_fudo_proveedor_guardar('QA sin vincular', null, true);
  insert into _r (caso, ok, detalle) select '10 Marcar «no es un proveedor» se lo saca', v_n = 2 and count(*) = 2, v_n::text
    from gastos where id in (v_c, v_d) and proveedor_id is null;
  perform gastos_fudo_proveedor_guardar('QA sin vincular', null, false);
  insert into _r (caso, ok, detalle) select '11 Volver a «sin vincular» borra el vínculo', count(*) = 0, null
    from gastos_fudo_proveedores where etiqueta = 'qa sin vincular';
  v_txt := pg_temp.falla(format('select gastos_fudo_proveedor_guardar(%L, %L, true)', 'QA sin vincular', v_meso));
  insert into _r (caso, ok, detalle) values ('12 Proveedor y «no es proveedor» a la vez: no', v_txt like '%no las dos cosas%', v_txt);

  -- El caso de la reunión.
  v_txt := pg_temp.falla(format('select pagos_registrar(%L, %L)',
    jsonb_build_object('fecha', current_date, 'forma', 'Transferencia', 'cuenta_id', v_cuenta, 'importe', 300),
    jsonb_build_array(jsonb_build_object('gasto_id', v_a, 'importe', 100), jsonb_build_object('gasto_id', v_b, 'importe', 200))));
  insert into _r (caso, ok, detalle) select '13 Dos facturas de Montecarlo se pagan juntas', v_txt is null and count(*) = 2 and count(distinct a.pago_id) = 1, v_txt
    from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id in (v_a, v_b) and p.anulado_en is null and p.proveedor_id = v_mont;
  perform gastos_fudo_proveedor_guardar('Montecarlo', v_meso);
  insert into _r (caso, ok, detalle) select '14 Cambiar el vínculo no toca lo pagado a nombre de otro', count(*) = 2, count(*)::text
    from gastos where id in (v_a, v_b) and proveedor_id = v_mont;
  insert into _r (caso, ok, detalle) select '15 …y sí el resto', count(*) = 0, count(*)::text
    from gastos where origen = 'fudo' and _gastos_fudo_etiqueta(null, fudo_proveedor) = 'montecarlo' and id not in (v_a, v_b) and proveedor_id is distinct from v_meso;
  perform gastos_fudo_proveedor_guardar('Montecarlo', v_mont);

  -- Mes cerrado: el proveedor se completa; todo lo demás sigue bloqueado.
  insert into periodos (periodo, estado) values (to_char(current_date, 'YYYY-MM'), 'cerrado')
    on conflict (periodo) do update set estado = 'cerrado';
  select md5((to_jsonb(g) - 'proveedor_id')::text) into v_h from gastos g where id = v_c;
  v_n := gastos_fudo_proveedor_guardar('QA sin vincular', v_meso);
  insert into _r (caso, ok, detalle) select '16 En un mes cerrado también se vincula, sin cambiar otra cosa',
    v_n = 2 and proveedor_id = v_meso and md5((to_jsonb(g) - 'proveedor_id')::text) = v_h, v_n::text from gastos g where id = v_c;
  v_txt := pg_temp.falla(format('update gastos set proveedor_id = null where id = %L', v_c));
  insert into _r (caso, ok, detalle) values ('17 Cambiarlo por otro camino en un mes cerrado sigue bloqueado', v_txt is not null, v_txt);
  v_txt := pg_temp.falla(format('update gastos set monto = 1 where id = %L', v_c));
  insert into _r (caso, ok, detalle) values ('18 El importe en un mes cerrado sigue bloqueado', v_txt is not null, v_txt);
  update periodos set estado = 'abierto' where periodo = to_char(current_date, 'YYYY-MM');

  -- Compras no propone gastos de Fudo.
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  insert into _r (caso, ok, detalle) select '19 Compras no propone un gasto de Fudo para una factura', count(*) = 0, count(*)::text
    from compras_buscar_gasto_candidato(v_meso, 300, current_date) where id = v_c;
end $$;

-- Permisos.
set local role authenticated;
do $$
declare v_txt text;
begin
  perform pg_temp.como('77753cb5-e303-4dbe-96c5-77e9b136798a');
  insert into _r (caso, ok, detalle) select '20 Tesorería (Ceci) ve la lista', count(*) > 0, count(*)::text from gastos_fudo_proveedores_lista();
  v_txt := pg_temp.falla('insert into gastos_fudo_proveedores (etiqueta, texto, no_es_proveedor) values (''qa x'', ''qa x'', true)');
  insert into _r (caso, ok, detalle) values ('21 La tabla no se escribe directo', v_txt is not null, v_txt);
  perform pg_temp.como('77e9f130-1008-4934-97d1-08c859e7830b');
  insert into _r (caso, ok, detalle) select '22 Directiva no ve la lista', count(*) = 0, count(*)::text from gastos_fudo_proveedores_lista();
  v_txt := pg_temp.falla('select gastos_fudo_proveedor_guardar(''QA sin vincular'', null, true)');
  insert into _r (caso, ok, detalle) values ('23 Directiva no vincula', v_txt like '%permiso%', v_txt);
  perform pg_temp.como('b716e74f-91c7-4fa7-a8e0-aab0ff2de18d');
  insert into _r (caso, ok, detalle) select '24 Fábrica no ve la lista ni la tabla',
    (select count(*) from gastos_fudo_proveedores_lista()) = 0 and (select count(*) from gastos_fudo_proveedores) = 0, null;
end $$;
reset role;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
