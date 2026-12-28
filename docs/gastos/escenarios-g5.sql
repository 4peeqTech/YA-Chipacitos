-- Escenarios de Gastos y pagos G5: pagos como documento (un pago, varias aplicaciones).
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g5.sql
--
-- Antes de aplicar la migración: "begin;" + 20261210120000_gastos_pagos_documento.sql + este archivo sin su "begin;".
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role, anon;
grant usage on sequence _r_n_seq to authenticated, service_role, anon;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

select set_config('app.rol_original', current_user, true);
create function pg_temp.yo() returns void language plpgsql as $$
begin
  perform set_config('role', current_setting('app.rol_original'), true);
end $$;

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;

-- Gasto de prueba de $monto de un proveedor, en un local, con vencimientos opcionales.
create function pg_temp.gasto(p_prov uuid, p_local text, p_monto numeric, p_fecha date, p_venc jsonb default null, p_comp jsonb default null)
returns uuid language sql as $$
  select gastos_guardar(p_fecha => p_fecha, p_local => p_local, p_cuenta => '5.1.01.01', p_proveedor_id => p_prov,
    p_monto => p_monto, p_forma_pago => 'Transferencia', p_observaciones => 'QA G5',
    p_comprobante => coalesce(p_comp, '{"tipo": "sin_factura", "motivo": "QA G5"}'::jsonb), p_vencimientos => p_venc);
$$;

create function pg_temp.estado(p uuid) returns text language sql as $$ select estado from gastos where id = p $$;

-- La migración (como postgres): cada pago viejo es un pago con su aplicación, mismo id e importe.
insert into _r (caso, ok, detalle) values
  ('01 cada aplicación tiene su pago', not exists (select 1 from gastos_pagos where pago_id is null), null),
  ('02 los pagos migrados conservan id e importe',
     not exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.id = p.id and a.monto <> p.importe), null),
  ('03 existe la forma «Saldo a favor»', (select tipo from formas_pago where nombre = 'Saldo a favor') = 'saldo_a_favor', null);

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  v_banco uuid; v_caja uuid; v_prov uuid; v_otro uuid;
  g1 uuid; g2 uuid; g3 uuid; g4 uuid; g5 uuid; gv uuid; gf uuid; gn uuid; gx uuid; gy uuid; gz uuid;
  p1 uuid; p2 uuid; pv uuid; e text; s numeric; n int; x record;
begin
  v_banco := cuentas_guardar(null, '{"nombre": "QA Esc G5 Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 1000000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_caja  := cuentas_guardar(null, '{"nombre": "QA Esc G5 Caja", "tipo": "efectivo", "unidad": "YA! PARAGUAY", "saldo_inicial": 100000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_prov  := proveedores_alta_rapida('QA G5 Prov', '20-99999994-9', '5.1.01.01');
  v_otro  := proveedores_alta_rapida('QA G5 Otro', '20-99999995-7', '5.1.01.01');

  -- Cinco gastos de dos locales del mismo proveedor en un pago.
  g1 := pg_temp.gasto(v_prov, 'YA! PARAGUAY', 10000, '2026-12-02');
  g2 := pg_temp.gasto(v_prov, 'YA! PARAGUAY', 10000, '2026-12-03');
  g3 := pg_temp.gasto(v_prov, 'YA! PARAGUAY', 10000, '2026-12-04');
  g4 := pg_temp.gasto(v_prov, 'YA! FABRICA', 10000, '2026-12-05');
  g5 := pg_temp.gasto(v_prov, 'YA! FABRICA', 10000, '2026-12-06');
  p1 := pagos_registrar(jsonb_build_object('fecha', '2026-12-07', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 50000),
                        jsonb_build_array(jsonb_build_object('gasto_id', g1), jsonb_build_object('gasto_id', g2), jsonb_build_object('gasto_id', g3),
                                          jsonb_build_object('gasto_id', g4), jsonb_build_object('gasto_id', g5)));
  select count(*) into n from gastos where id in (g1, g2, g3, g4, g5) and estado = 'Pagado';
  insert into _r (caso, ok, detalle) values ('04 cinco gastos de dos locales en un pago: todos Pagado', n = 5, n::text);
  select count(*) into n from gastos_pagos where pago_id = p1;
  insert into _r (caso, ok, detalle) values ('05 un pago, cinco aplicaciones', n = 5, n::text);
  s := cuentas_saldo(v_banco, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('06 el banco baja 50.000 una sola vez', s = 950000, s::text);

  -- Anular el pago devuelve todo a pendiente y el banco vuelve.
  perform pagos_anular(p1, 'QA G5 transferencia rechazada');
  select count(*) into n from gastos where id in (g1, g2, g3, g4, g5) and estado = 'Pendiente de pago';
  insert into _r (caso, ok, detalle) values ('07 anular el pago: los cinco vuelven a pendiente', n = 5, n::text);
  insert into _r (caso, ok, detalle) values ('08 y el banco vuelve a 1.000.000', cuentas_saldo(v_banco, '2026-12-31') = 1000000, cuentas_saldo(v_banco, '2026-12-31')::text);
  e := pg_temp.err(format($q$select pagos_anular(%L, 'otra vez')$q$, p1));
  insert into _r (caso, ok, detalle) values ('09 anular dos veces: rechazado', e like 'Ese pago ya está anulado%', e);

  -- Pago parcial de 50.000 sobre 80.000 en dos vencimientos de 40.000: de lo más viejo a lo más nuevo.
  gv := pg_temp.gasto(v_prov, 'YA! PARAGUAY', 80000, '2026-12-01',
          '[{"fecha": "2026-12-31", "importe": 40000}, {"fecha": "2027-01-30", "importe": 40000}]'::jsonb);
  pv := pagos_registrar(jsonb_build_object('fecha', '2026-12-08', 'forma', 'Efectivo', 'cuenta_id', v_caja, 'importe', 50000),
                        jsonb_build_array(jsonb_build_object('gasto_id', gv)));
  insert into _r (caso, ok, detalle) values ('10 pago parcial: Parcial', pg_temp.estado(gv) = 'Parcial', pg_temp.estado(gv));
  select string_agg(nro || ':' || saldo, ' ' order by nro) into e from gastos_vencimientos_saldo(gv);
  insert into _r (caso, ok, detalle) values ('11 el primer vencimiento queda saldado y al segundo le faltan 30.000', e = '1:0.00 2:30000.00', e);
  select count(*), sum(importe) into n, s from gastos_agenda() where gasto_id = gv;
  insert into _r (caso, ok, detalle) values ('12 la agenda muestra solo el vencimiento con saldo', n = 1 and s = 30000, n || ' / ' || s);

  -- Mezclar proveedores: rechazado.
  gx := pg_temp.gasto(v_otro, 'YA! PARAGUAY', 5000, '2026-12-02');
  select vence into x from gastos_agenda() where gasto_id = gx;
  insert into _r (caso, ok, detalle) values ('12b un gasto sin vencimiento vence en su fecha', x.vence = date '2026-12-02', coalesce(x.vence::text, 'null'));
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Transferencia", "cuenta_id": "%s", "importe": 15000}'::jsonb,
       '[{"gasto_id": "%s"}, {"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g1, gx));
  insert into _r (caso, ok, detalle) values ('13 mezclar proveedores: rechazado', e like 'Todos los gastos de un pago tienen que ser del mismo proveedor%', e);

  -- Forma y cuenta que no coinciden; cta. cte.; importe de más.
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Efectivo", "cuenta_id": "%s", "importe": 10000}'::jsonb,
       '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g1));
  insert into _r (caso, ok, detalle) values ('14 efectivo desde un banco: rechazado', e like 'Con Efectivo la plata sale de una cuenta de tipo%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Cta. Cte.", "importe": 10000}'::jsonb,
       '[{"gasto_id": "%s"}]'::jsonb)$q$, g1));
  insert into _r (caso, ok, detalle) values ('15 cuenta corriente no es un pago', e like 'Cuenta corriente no es una forma de pago%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Transferencia", "cuenta_id": "%s", "importe": 12000}'::jsonb,
       '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g1));
  insert into _r (caso, ok, detalle) values ('16 pagar más de lo que falta: rechazado', e like 'El importe supera lo que falta pagar%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Transferencia", "cuenta_id": "%s", "importe": 10000}'::jsonb,
       '[{"gasto_id": "%s", "monto": 6000}, {"gasto_id": "%s", "monto": 3000}]'::jsonb)$q$, v_banco, g1, g2));
  insert into _r (caso, ok, detalle) values ('17 aplicaciones que no suman el importe: rechazado', e like 'Lo que aplicás%', e);

  -- Aplicaciones elegidas a mano.
  p2 := pagos_registrar(jsonb_build_object('fecha', '2026-12-08', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 15000),
                        jsonb_build_array(jsonb_build_object('gasto_id', g1, 'monto', 10000), jsonb_build_object('gasto_id', g2, 'monto', 5000)));
  insert into _r (caso, ok, detalle) values ('18 a mano: el primero Pagado y el segundo Parcial',
    pg_temp.estado(g1) = 'Pagado' and pg_temp.estado(g2) = 'Parcial', pg_temp.estado(g1) || ' / ' || pg_temp.estado(g2));

  -- Nota de crédito aplicada: baja el total.
  gz := pg_temp.gasto(v_prov, 'YA! FABRICA', 30000, '2026-12-03', null, '{"tipo": "B", "numero": "1-901"}'::jsonb);
  gn := pg_temp.gasto(v_prov, 'YA! FABRICA', 5000, '2026-12-04', null, '{"tipo": "NC", "numero": "1-902"}'::jsonb);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Transferencia", "cuenta_id": "%s", "importe": 5000}'::jsonb,
       '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, gn));
  insert into _r (caso, ok, detalle) values ('19 una NC sola no se paga', e like 'Una nota de crédito no se paga%', e);
  perform pagos_registrar(jsonb_build_object('fecha', '2026-12-08', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 25000),
                          jsonb_build_array(jsonb_build_object('gasto_id', gz), jsonb_build_object('gasto_id', gn)));
  insert into _r (caso, ok, detalle) values ('20 NC aplicada: factura de 30.000 pagada con 25.000 y la NC aplicada',
    pg_temp.estado(gz) = 'Pagado' and pg_temp.estado(gn) = 'Pagado', pg_temp.estado(gz) || ' / ' || pg_temp.estado(gn));
  select pagado, saldo into x from v_gastos where id = gn;
  insert into _r (caso, ok, detalle) values ('21 la NC muestra lo aplicado y saldo 0', x.pagado = 5000 and x.saldo = 0, x.pagado || ' / ' || x.saldo);

  -- Saldo a favor: lo deja un pago con sobrante (en G6, un cheque de terceros; acá se simula).
  perform pg_temp.yo();
  insert into pagos (fecha, proveedor_id, forma_pago, cuenta_id, importe, origen) values ('2026-12-08', v_prov, 'Transferencia', v_banco, 7000, 'app');
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  insert into _r (caso, ok, detalle) values ('22 saldo a favor del proveedor: 7.000', proveedores_saldo_favor(v_prov) = 7000, proveedores_saldo_favor(v_prov)::text);
  perform pagos_registrar(jsonb_build_object('fecha', '2026-12-09', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 3000, 'usar_a_favor', 7000),
                          jsonb_build_array(jsonb_build_object('gasto_id', g3)));
  insert into _r (caso, ok, detalle) values ('23 se usa en el pago siguiente: 3.000 + 7.000 a favor pagan 10.000',
    pg_temp.estado(g3) = 'Pagado' and proveedores_saldo_favor(v_prov) = 0, pg_temp.estado(g3) || ' / ' || proveedores_saldo_favor(v_prov));
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-09", "forma": "Saldo a favor", "importe": 0}'::jsonb, '[{"gasto_id": "%s"}]'::jsonb)$q$, g4));
  insert into _r (caso, ok, detalle) values ('24 sin saldo a favor no se paga con «Saldo a favor»', e like 'El proveedor no tiene saldo a favor%', e);

  -- Pago de FUDO: sigue figurando, con la caja del local.
  perform gastos_fudo_aplicar('YA! VERA',
    '[{"fudo_id": "QA-G5-1", "fecha": "2026-12-05", "monto": 1500, "proveedor": "QA Fudo", "estado": "PAID",
       "pagos": [{"id": "QA-G5-P1", "fecha": "2026-12-05", "monto": 1500, "forma": "Efectivo"}]}]'::jsonb, false, 'boton');
  select g.id, g.estado, p.origen, c.nombre caja into x
  from gastos g join gastos_pagos a on a.gasto_id = g.id join pagos p on p.id = a.pago_id left join cajas c on c.id = p.cuenta_id
  where g.local = 'YA! VERA' and g.fudo_id = 'QA-G5-1';
  gf := x.id;
  insert into _r (caso, ok, detalle) values ('25 un pago de Fudo entra pagado, con la caja del local', x.estado = 'Pagado' and x.origen = 'fudo' and x.caja = 'Vera', x.estado || ' ' || x.origen || ' ' || x.caja);
  perform gastos_fudo_aplicar('YA! VERA',
    '[{"fudo_id": "QA-G5-1", "fecha": "2026-12-05", "monto": 1500, "proveedor": "QA Fudo", "estado": "PAID",
       "pagos": [{"id": "QA-G5-P1", "fecha": "2026-12-05", "monto": 1500, "forma": "Efectivo"}]}]'::jsonb, false, 'boton');
  select count(*) into n from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = gf and p.anulado_en is null;
  insert into _r (caso, ok, detalle) values ('26 sincronizar otra vez no lo duplica', n = 1, n::text);
  e := pg_temp.err(format($q$select pagos_anular((select pago_id from gastos_pagos where gasto_id = %L), 'x')$q$, gf));
  insert into _r (caso, ok, detalle) values ('27 un pago de Fudo no se anula desde la app', e like 'Ese pago viene de Fudo%', e);

  -- Lo viejo sigue andando: registrar y anular con las RPC de antes.
  gy := pg_temp.gasto(v_prov, 'YA! PARAGUAY', 4000, '2026-12-02');
  p2 := gastos_registrar_pago(gy, '2026-12-09', 'Efectivo', 'QA Esc G5 Caja', null, 4000);
  insert into _r (caso, ok, detalle) values ('28 gastos_registrar_pago (la de antes) crea un pago', pg_temp.estado(gy) = 'Pagado'
    and exists (select 1 from pagos where id = p2 and cuenta_id = v_caja), pg_temp.estado(gy));
  perform gastos_anular_pago(p2, null);
  insert into _r (caso, ok, detalle) values ('29 gastos_anular_pago (la de antes) lo anula', pg_temp.estado(gy) = 'Pendiente de pago', pg_temp.estado(gy));

  -- Pago inicial al cargar el gasto («Ya está pagado»).
  gy := gastos_guardar(p_fecha => '2026-12-09', p_local => 'YA! PARAGUAY', p_cuenta => '5.1.01.01', p_proveedor_id => v_prov,
    p_monto => 2500, p_forma_pago => 'Efectivo', p_observaciones => 'QA G5',
    p_comprobante => '{"tipo": "ticket"}'::jsonb, p_pago => '{"fecha_pago": "2026-12-09", "caja": "QA Esc G5 Caja"}'::jsonb);
  insert into _r (caso, ok, detalle) values ('30 «Ya está pagado» crea el pago con la cuenta', pg_temp.estado(gy) = 'Pagado'
    and exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = gy and p.cuenta_id = v_caja), pg_temp.estado(gy));

  -- La caja: 100.000 − 50.000 (parcial) − 2.500 (ya pagado); el de 4.000 se anuló.
  s := cuentas_saldo(v_caja, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('31 la caja lee los pagos nuevos', s = 47500, s::text);

  -- Reglas que siguen.
  e := pg_temp.err(format($q$select gastos_anular(%L, 'x')$q$, gv));
  insert into _r (caso, ok, detalle) values ('32 un gasto con pagos no se anula', e like 'Este gasto tiene pagos registrados%', e);
  e := pg_temp.err(format($q$update gastos set comprobante_tipo = 'NC' where id = %L$q$, gv));
  insert into _r (caso, ok, detalle) values ('33 un gasto con pagos no pasa a NC', e like 'Este gasto tiene pagos%', e);
  select count(*) into n from compras_buscar_gasto_candidato(v_prov, 10000, '2026-12-03');
  insert into _r (caso, ok, detalle) values ('34 Compras sigue encontrando el gasto para vincular la factura', n >= 1, n::text);

  -- Débito automático: el gasto que se repite con cuenta aparece «a confirmar».
  perform pg_temp.yo();
  insert into gastos_recurrentes (nombre, local, cuenta, proveedor_id, monto, forma_pago, dia_del_mes, vence_dia, desde, activo, cuenta_debito_id)
  values ('QA G5 débito', 'YA! FABRICA', '5.1.01.01', v_prov, 9000, 'Debito automatico', 5, 5, '2026-12-01', true, v_banco) returning id into gx;
  update gastos set recurrente_id = gx, forma_pago = 'Debito automatico' where id = g5;
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  select debito_cuenta_id into x from gastos_agenda() where gasto_id = g5;
  insert into _r (caso, ok, detalle) values ('35 débito automático a confirmar en la agenda', x.debito_cuenta_id = v_banco, coalesce(x.debito_cuenta_id::text, 'null'));
end $$;

-- Correcciones del QA de G5.
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
do $$
declare
  v_banco uuid; v_caja uuid; v_prov uuid; v_otro uuid; g1 uuid; g2 uuid; gn uuid; gs uuid; gr uuid; v_rec uuid; e text; x record; n int;
begin
  v_banco := cuentas_guardar(null, '{"nombre": "QA Esc G5b Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 100000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_caja  := cuentas_guardar(null, '{"nombre": "QA Esc G5b Caja", "tipo": "efectivo", "unidad": "YA! PARAGUAY", "saldo_inicial": 100000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_prov  := proveedores_alta_rapida('QA G5b Prov', '20-99999998-1', '5.1.01.01');
  v_otro  := proveedores_alta_rapida('QA G5b Otro', '20-99999988-4', '5.1.01.01');

  -- Un gasto sin comprobante (como los de Fudo y los que se repiten) se paga.
  perform pg_temp.yo();
  insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, origen, observaciones)
  values ('2026-12-02', 'YA! PARAGUAY', '5.1.01.01', v_prov, 3000, 'Efectivo', 'Pendiente de pago', 'fudo', 'QA G5b') returning id into gs;
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  select es_nc into x from gastos_agenda() where gasto_id = gs;
  insert into _r (caso, ok, detalle) values ('39 la agenda no toma como NC a un gasto sin comprobante', x.es_nc = false, coalesce(x.es_nc::text, 'null'));
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Efectivo", "cuenta_id": "%s", "importe": 3000}'::jsonb, '[{"gasto_id": "%s"}]'::jsonb)$q$, v_caja, gs));
  insert into _r (caso, ok, detalle) values ('40 un gasto sin comprobante se paga', e is null and pg_temp.estado(gs) = 'Pagado', coalesce(e, pg_temp.estado(gs)));

  -- Una NC aplicada no vuelve a ser factura; un gasto con pagos no cambia de proveedor.
  g1 := pg_temp.gasto(v_prov, 'YA! FABRICA', 10000, '2026-12-03', null, '{"tipo": "B", "numero": "1-801"}'::jsonb);
  gn := pg_temp.gasto(v_prov, 'YA! FABRICA', 2000, '2026-12-03', null, '{"tipo": "NC", "numero": "1-802"}'::jsonb);
  perform pagos_registrar(jsonb_build_object('fecha', '2026-12-08', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 8000),
                          jsonb_build_array(jsonb_build_object('gasto_id', g1), jsonb_build_object('gasto_id', gn)));
  e := pg_temp.err(format($q$update gastos set comprobante_tipo = 'B' where id = %L$q$, gn));
  insert into _r (caso, ok, detalle) values ('41 una NC aplicada no vuelve a ser factura', e like 'Esta nota de crédito ya se usó en un pago%', e);
  e := pg_temp.err(format($q$select gastos_guardar(p_id => %L, p_fecha => '2026-12-03', p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => %L,
       p_monto => 10000, p_forma_pago => 'Transferencia', p_observaciones => 'QA G5', p_motivo => 'otro proveedor')$q$, g1, v_otro));
  insert into _r (caso, ok, detalle) values ('42 un gasto con pagos no cambia de proveedor', e like 'Este gasto ya tiene pagos: el proveedor no se cambia%', e);

  -- El mismo gasto dos veces en un pago.
  g2 := pg_temp.gasto(v_prov, 'YA! FABRICA', 1000, '2026-12-04');
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Transferencia", "cuenta_id": "%s", "importe": 1600}'::jsonb,
       '[{"gasto_id": "%s", "monto": 800}, {"gasto_id": "%s", "monto": 800}]'::jsonb)$q$, v_banco, g2, g2));
  insert into _r (caso, ok, detalle) values ('43 el mismo gasto dos veces en un pago: rechazado', e like 'Un gasto aparece dos veces%', e);

  -- «Saldo a favor» sin importe, con más saldo que deuda: usa solo lo que falta.
  perform pg_temp.yo();
  insert into pagos (fecha, proveedor_id, forma_pago, cuenta_id, importe, origen) values ('2026-12-08', v_prov, 'Transferencia', v_banco, 5000, 'app');
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-09", "forma": "Saldo a favor", "importe": 0}'::jsonb, '[{"gasto_id": "%s"}]'::jsonb)$q$, g2));
  insert into _r (caso, ok, detalle) values ('44 «Saldo a favor» usa solo lo que falta y deja el resto',
    e is null and pg_temp.estado(g2) = 'Pagado' and proveedores_saldo_favor(v_prov) = 4000, coalesce(e, proveedores_saldo_favor(v_prov)::text));

  -- NC mayor que las facturas elegidas.
  gn := pg_temp.gasto(v_prov, 'YA! FABRICA', 3000, '2026-12-04', null, '{"tipo": "NC", "numero": "1-803"}'::jsonb);
  g2 := pg_temp.gasto(v_prov, 'YA! FABRICA', 1000, '2026-12-04');
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Transferencia", "cuenta_id": "%s", "importe": 100}'::jsonb,
       '[{"gasto_id": "%s"}, {"gasto_id": "%s"}]'::jsonb)$q$, v_banco, gn, g2));
  insert into _r (caso, ok, detalle) values ('45 NC mayor que las facturas: lo dice claro', e like 'Las notas de crédito elegidas superan%', e);

  -- «Ya está pagado» al cargar: la cuenta tiene que existir y coincidir con la forma.
  e := pg_temp.err(format($q$select gastos_guardar(p_fecha => '2026-12-09', p_local => 'YA! PARAGUAY', p_cuenta => '5.1.01.01', p_proveedor_id => %L,
       p_monto => 500, p_forma_pago => 'Efectivo', p_comprobante => '{"tipo": "ticket"}'::jsonb, p_pago => '{"fecha_pago": "2026-12-09", "caja": "No existe"}'::jsonb)$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('46 «Ya está pagado» con una cuenta que no existe: rechazado', e like 'No encontramos la cuenta%', e);
  e := pg_temp.err(format($q$select gastos_guardar(p_fecha => '2026-12-09', p_local => 'YA! PARAGUAY', p_cuenta => '5.1.01.01', p_proveedor_id => %L,
       p_monto => 500, p_forma_pago => 'Transferencia', p_comprobante => '{"tipo": "ticket"}'::jsonb, p_pago => '{"fecha_pago": "2026-12-09", "caja": "QA Esc G5b Caja"}'::jsonb)$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('47 «Ya está pagado» con transferencia desde una caja: rechazado', e like 'Con Transferencia la plata sale de una cuenta de tipo%', e);

  -- Débito automático: cuenta la forma del gasto que se repite (aunque el gasto del mes se haya generado antes).
  perform pg_temp.yo();
  insert into gastos_recurrentes (nombre, local, cuenta, proveedor_id, monto, forma_pago, dia_del_mes, vence_dia, desde, activo, cuenta_debito_id)
  values ('QA G5b débito', 'YA! FABRICA', '5.1.01.01', v_prov, 9000, 'Debito automatico', 5, 5, '2026-12-01', true, v_banco) returning id into v_rec;
  insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, origen, recurrente_id, observaciones)
  values ('2026-12-05', 'YA! FABRICA', '5.1.01.01', v_prov, 9000, 'Transferencia', 'Pendiente de pago', 'recurrente', v_rec, 'QA G5b') returning id into gr;
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  select debito_cuenta_id into x from gastos_agenda() where gasto_id = gr;
  insert into _r (caso, ok, detalle) values ('48 débito: la agenda toma la forma del gasto que se repite', x.debito_cuenta_id = v_banco, coalesce(x.debito_cuenta_id::text, 'null'));
end $$;

-- Sin permiso (Local QA).
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$
declare e text;
begin
  e := pg_temp.err($q$select pagos_registrar('{"fecha": "2026-12-08", "forma": "Efectivo", "importe": 1}'::jsonb, '[]'::jsonb)$q$);
  insert into _r (caso, ok, detalle) values ('36 sin permiso: no registra pagos', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select * from gastos_agenda()$q$);
  insert into _r (caso, ok, detalle) values ('37 sin permiso: no ve la agenda', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select * from gastos_vencimientos_saldo((select id from gastos limit 1))$q$);
  insert into _r (caso, ok, detalle) values ('49 sin permiso: no ve vencimientos ajenos', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select proveedores_saldo_favor((select id from proveedores limit 1))$q$);
  insert into _r (caso, ok, detalle) values ('50 sin permiso: no ve el saldo a favor', e like 'No tenés permiso%', e);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
