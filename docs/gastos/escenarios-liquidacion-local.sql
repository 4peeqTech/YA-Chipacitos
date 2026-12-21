-- Escenarios de la liquidación con compras elegidas (20261222090000) y de los gastos del local con
-- cuenta del plan (20261222110000 + 20261222130000). Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-liquidacion-local.sql
--
-- Usa el local de prueba «YA! LOCAL QA (PRUEBA)» (inactivo) y su «Caja Local QA (guía)».
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role, anon;
grant usage on sequence _r_n_seq to authenticated, service_role, anon;
create temp table _v (k text primary key, id uuid);
grant all on _v to authenticated, service_role, anon;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
end $$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;
create function pg_temp.v(p text) returns uuid language sql as $$ select id from _v where k = p $$;
create function pg_temp.saldo(p uuid) returns numeric language sql as $$ select round(monto - _gasto_pagado(id), 2) from gastos where id = p $$;
create function pg_temp.liquidar(p_ef numeric, p_gastos jsonb) returns jsonb language sql as $$
  select liquidacion_registrar(jsonb_build_object(
    'local', 'YA! LOCAL QA (PRUEBA)', 'desde', '2026-12-21', 'fecha', '2026-12-21',
    'efectivo', p_ef, 'efectivo_origen', '49daf5f8-ab2f-448b-8507-0ce18db73108',
    'efectivo_destino', (select id from cajas where tipo = 'efectivo' and unidad is distinct from 'YA! LOCAL QA (PRUEBA)' order by nombre limit 1),
    'transferencia', 0) || case when p_gastos is null then '{}'::jsonb else jsonb_build_object('gastos', p_gastos) end);
$$;

-- Tres compras internas del local (de la más vieja a la más nueva): 100, 200 y 300.
-- Directo en la tabla: el local de prueba está inactivo y gastos_guardar no lo acepta.
do $$
declare i int; v uuid;
begin
  for i in 1..3 loop
    insert into gastos (fecha, local, cuenta, monto, forma_pago, estado, observaciones, created_by, origen, periodo,
                        comprobante_tipo, sin_proveedor_motivo, created_at)
    values ('2026-12-21', 'YA! LOCAL QA (PRUEBA)', '5.1.04.01', i * 100, 'Transferencia', 'Pendiente de pago',
            'QA escenario compra ' || i, '37794588-426a-4699-85df-889b6b828e07', 'manual', '2026-12',
            'sin_factura', 'QA escenario', now() + make_interval(secs => i))
    returning id into v;
    insert into _v values ('c' || i, v);
  end loop;
end $$;

do $$
declare r jsonb; e text;
begin
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  -- 1. Elegida solo la segunda: se paga esa y lo que sobra queda a favor.
  r := pg_temp.liquidar(250, jsonb_build_array(pg_temp.v('c2')));
  insert into _r (caso, ok, detalle) values ('01 elegida la 2: queda paga solo esa',
    pg_temp.saldo(pg_temp.v('c2')) = 0 and pg_temp.saldo(pg_temp.v('c1')) = 100 and pg_temp.saldo(pg_temp.v('c3')) = 300,
    format('c1=%s c2=%s c3=%s', pg_temp.saldo(pg_temp.v('c1')), pg_temp.saldo(pg_temp.v('c2')), pg_temp.saldo(pg_temp.v('c3'))));
  insert into _r (caso, ok, detalle) values ('02 lo que sobra (50) queda a favor', (r->>'a_favor')::numeric = 50, r::text);
  -- 2. Ninguna elegida: todo queda a favor.
  r := pg_temp.liquidar(10, '[]'::jsonb);
  insert into _r (caso, ok, detalle) values ('03 ninguna elegida: no paga nada y suma a favor',
    (r->>'aplicado')::numeric = 0 and (r->>'a_favor')::numeric = 60 and pg_temp.saldo(pg_temp.v('c1')) = 100, r::text);
  -- 3. Sin elegir (como antes): primero lo que tenía a favor, de la más vieja a la más nueva.
  r := pg_temp.liquidar(100, null);
  insert into _r (caso, ok, detalle) values ('04 sin elegir: a favor primero, de la más vieja a la más nueva',
    pg_temp.saldo(pg_temp.v('c1')) = 0 and pg_temp.saldo(pg_temp.v('c3')) = 240 and (r->>'a_favor')::numeric = 0,
    format('c1=%s c3=%s %s', pg_temp.saldo(pg_temp.v('c1')), pg_temp.saldo(pg_temp.v('c3')), r));
  -- 4. Una compra que ya no está pendiente no se puede elegir.
  e := pg_temp.err(format($q$select pg_temp.liquidar(10, jsonb_build_array(%L))$q$, pg_temp.v('c1')));
  insert into _r (caso, ok, detalle) values ('05 elegir una ya paga: error', e like 'Una de las compras elegidas ya no está pendiente%', e);
  -- 5. El pago de una liquidación no se anula desde el gasto.
  e := pg_temp.err(format($q$select pagos_anular(%L, 'QA')$q$,
    (select pago_id from liquidaciones_locales where local = 'YA! LOCAL QA (PRUEBA)' and anulado_en is null order by orden desc limit 1)));
  insert into _r (caso, ok, detalle) values ('06 pagos_anular de una liquidación: error', e like 'Ese pago es de la liquidación%', e);
  -- 6. Anular la liquidación (la más nueva) sí: devuelve lo que pagó y lo que tenía a favor.
  e := pg_temp.err(format($q$select liquidacion_anular(%L, 'QA')$q$,
    (select id from liquidaciones_locales where local = 'YA! LOCAL QA (PRUEBA)' and anulado_en is null order by orden desc limit 1)));
  insert into _r (caso, ok, detalle) values ('07 anular la liquidación: vuelve a como estaba',
    e is null and pg_temp.saldo(pg_temp.v('c1')) = 100 and pg_temp.saldo(pg_temp.v('c3')) = 300 and _liquidacion_a_favor('YA! LOCAL QA (PRUEBA)') = 60,
    coalesce(e, format('c1=%s c3=%s a_favor=%s', pg_temp.saldo(pg_temp.v('c1')), pg_temp.saldo(pg_temp.v('c3')), _liquidacion_a_favor('YA! LOCAL QA (PRUEBA)'))));
end $$;

-- Gastos del local con cuenta del plan.
do $$
declare v uuid; e text;
begin
  perform pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
  v := gastos_local_cargar(jsonb_build_object('local', 'YA! LOCAL QA (PRUEBA)', 'fecha', '2026-12-21', 'monto', 500,
    'detalle', 'QA escenario sin pagar', 'comprobante', 'sin_factura', 'cuenta', '5.1.01.01', 'pagado', false));
  insert into _v values ('l1', v);
  insert into _r (caso, ok, detalle) select '08 local sin pagar: pendiente, sin pagos, a revisar',
    g.estado = 'Pendiente de pago' and g.revisar_cuenta and g.cuenta = '5.1.01.01'
      and not exists (select 1 from gastos_pagos a where a.gasto_id = v), g.estado from gastos g where g.id = v;
  v := gastos_local_cargar(jsonb_build_object('local', 'YA! LOCAL QA (PRUEBA)', 'fecha', '2026-12-21', 'monto', 700,
    'detalle', 'QA escenario pagado', 'comprobante', 'sin_factura', 'cuenta', '5.1.01.01', 'pagado', true));
  insert into _v values ('l2', v);
  insert into _r (caso, ok, detalle) select '09 local pagado con la caja: pagado y a revisar',
    g.estado = 'Pagado' and g.revisar_cuenta, g.estado from gastos g where g.id = v;
  e := pg_temp.err($q$select gastos_local_cargar(jsonb_build_object('local', 'YA! LOCAL QA (PRUEBA)', 'fecha', '2026-12-21',
    'monto', 10, 'detalle', 'QA', 'comprobante', 'sin_factura', 'cuenta', '5.1.04.01', 'pagado', false))$q$);
  insert into _r (caso, ok, detalle) values ('10 local con una compra interna: error', e = 'Elegí un tipo de gasto de la lista.', e);
end $$;

-- Administración edita sin cambiar la cuenta: queda revisado y el local ya no lo anula.
do $$
declare e text;
begin
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  update gastos set observaciones = 'QA escenario sin pagar (editado)' where id = pg_temp.v('l1');
  insert into _r (caso, ok, detalle) select '11 Administración edita: deja de estar a revisar', not revisar_cuenta, revisar_cuenta::text
    from gastos where id = pg_temp.v('l1');
  perform pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
  e := pg_temp.err(format($q$select gastos_local_anular(%L, 'QA')$q$, pg_temp.v('l1')));
  insert into _r (caso, ok, detalle) values ('12 el local no anula lo que Administración ya editó', e like 'Administración ya revisó%', e);
  -- Una actualización del sistema (sin usuario) no lo da por revisado.
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
  update gastos set cuenta = '5.1.01.02' where id = pg_temp.v('l2');
  insert into _r (caso, ok, detalle) select '13 cambio del sistema: sigue a revisar', revisar_cuenta, revisar_cuenta::text
    from gastos where id = pg_temp.v('l2');
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
