-- Escenarios de Gastos y pagos G6: cheques propios (y E-Cheq) y de terceros.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g6.sql
--
-- Antes de aplicar la migración: "begin;" + 20261210140000_gastos_cheques.sql + este archivo sin su "begin;".
-- Desde G7 (20261210160000) los cheques de terceros entran a la cartera con un cobro: este archivo corre sobre ese modelo.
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

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;

create function pg_temp.gasto(p_prov uuid, p_monto numeric, p_fecha date, p_venc jsonb default null)
returns uuid language sql as $$
  select gastos_guardar(p_fecha => p_fecha, p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => p_prov,
    p_monto => p_monto, p_forma_pago => 'Transferencia', p_observaciones => 'QA G6',
    p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G6"}'::jsonb, p_vencimientos => p_venc);
$$;

create function pg_temp.estado(p uuid) returns text language sql as $$ select estado from gastos where id = p $$;
create function pg_temp.pagado(p uuid) returns numeric language sql as $$ select pagado from v_gastos where id = p $$;
create function pg_temp.est(p uuid) returns text language sql as $$ select estado from cheques where id = p $$;

-- Un cheque de terceros a la cartera: un cobro con ese cheque (G7).
create function pg_temp.cartera(p_numero text, p_importe numeric) returns uuid language plpgsql as $$
declare
  v_cli uuid;
  v_cobro uuid;
begin
  select id into v_cli from clientes where nombre = 'QA G6 Cliente' and activo;
  if v_cli is null then v_cli := clientes_alta_rapida('QA G6 Cliente', null); end if;
  v_cobro := cobros_registrar(jsonb_build_object('fecha', '2026-12-03', 'cliente_id', v_cli, 'unidad', 'YA! FABRICA', 'forma', 'Cheque de terceros'),
    jsonb_build_array(jsonb_build_object('numero', p_numero, 'banco', 'Banco QA', 'librador', 'Cliente QA', 'cuit_librador', '20-99999996-5',
      'importe', p_importe, 'fecha_cobro', '2026-12-20')));
  return (select id from cheques where cobro_id = v_cobro);
end $$;

-- Pago con cheques de terceros.
create function pg_temp.pagar_terceros(p_cheques uuid[], p_gastos uuid[], p_fecha date default '2026-12-04') returns uuid language sql as $$
  select pagos_registrar(jsonb_build_object('fecha', p_fecha, 'forma', 'Cheque de terceros', 'cheque_ids', to_jsonb(p_cheques)),
    (select jsonb_agg(jsonb_build_object('gasto_id', g)) from unnest(p_gastos) g));
$$;

insert into _r (caso, ok, detalle) values
  ('01 existe la forma «Cheque de terceros»', (select tipo from formas_pago where nombre = 'Cheque de terceros') = 'cheque_terceros', null);

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  v_banco uuid; v_banco2 uuid; v_caja uuid; v_prov uuid; v_otro uuid;
  g1 uuid; g2 uuid; g3 uuid; g4 uuid; ga uuid; gb uuid; gc uuid; gd uuid; ge uuid; gf uuid; gg uuid; gh uuid;
  p1 uuid; p2 uuid; p3 uuid; p4 uuid; p5 uuid; p6 uuid; p9 uuid; p10 uuid;
  c3b uuid; t1 uuid; t2 uuid; t3 uuid; t4 uuid; t5 uuid; t6 uuid; t7 uuid; t8 uuid; t9 uuid; t10 uuid; t11 uuid; t12 uuid;
  x record; e text; n int; j jsonb;
begin
  v_banco  := cuentas_guardar(null, '{"nombre": "QA Esc G6 Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 1000000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_banco2 := cuentas_guardar(null, '{"nombre": "QA Esc G6 Banco 2", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 500000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_caja   := cuentas_guardar(null, '{"nombre": "QA Esc G6 Caja", "tipo": "efectivo", "unidad": "YA! FABRICA", "saldo_inicial": 100000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_prov   := proveedores_alta_rapida('QA G6 Prov', '20-99999996-5', '5.1.01.01');
  v_otro   := proveedores_alta_rapida('QA G6 Otro', '20-99999997-3', '5.1.01.01');

  -- ------------------------------------------------------------ cheque propio
  -- El gasto queda pagado al entregar el cheque; el banco baja recién al debitarse.
  g1 := pg_temp.gasto(v_prov, 80000, '2026-12-02');
  p1 := pagos_registrar(jsonb_build_object('fecha', '2026-12-03', 'forma', 'Cheque', 'cuenta_id', v_banco,
          'cheques', jsonb_build_array(jsonb_build_object('numero', 'QA-1001', 'fecha_cobro', '2026-12-20', 'importe', 80000))),
        jsonb_build_array(jsonb_build_object('gasto_id', g1)));
  insert into _r (caso, ok, detalle) values ('02 cheque propio: el gasto queda Pagado al entregarlo', pg_temp.estado(g1) = 'Pagado', pg_temp.estado(g1));
  select * into x from cheques where pago_id = p1;
  insert into _r (caso, ok, detalle) values ('03 el cheque queda entregado, del banco, emitido en la fecha del pago',
    x.estado = 'entregado' and x.tipo = 'propio' and x.cuenta_id = v_banco and x.fecha_emision = date '2026-12-03'
      and (select importe from pagos where id = p1) = 80000,
    x.estado || ' ' || x.tipo || ' ' || x.fecha_emision);
  insert into _r (caso, ok, detalle) values ('04 el banco no baja hasta el débito', cuentas_saldo(v_banco, '2026-12-31') = 1000000, cuentas_saldo(v_banco, '2026-12-31')::text);

  e := pg_temp.err(format($q$select cheques_marcar(%L, 'debitar', '{"fecha": "2026-12-02"}'::jsonb)$q$, x.id));
  insert into _r (caso, ok, detalle) values ('05 el débito no puede ser anterior al pago', e like 'El débito no puede ser anterior al pago%', e);
  j := cheques_marcar(x.id, 'debitar', '{"fecha": "2026-12-09"}'::jsonb);
  insert into _r (caso, ok, detalle) values ('06 debitado: el banco baja desde la fecha del débito',
    cuentas_saldo(v_banco, '2026-12-08') = 1000000 and cuentas_saldo(v_banco, '2026-12-09') = 920000,
    cuentas_saldo(v_banco, '2026-12-08') || ' / ' || cuentas_saldo(v_banco, '2026-12-09'));
  insert into _r (caso, ok, detalle) values ('07 el débito aparece en los movimientos del banco',
    exists (select 1 from cuentas_movimientos(v_banco) m where m.documento = 'cheques' and m.documento_id = x.id and m.importe = -80000 and m.fecha = date '2026-12-09'), null);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'debitar', '{"fecha": "2026-12-09"}'::jsonb)$q$, x.id));
  insert into _r (caso, ok, detalle) values ('08 debitar dos veces: rechazado', e like 'El cheque N° QA-1001 está debitado%', e);
  e := pg_temp.err(format($q$select pagos_anular(%L, 'QA G6')$q$, p1));
  insert into _r (caso, ok, detalle) values ('09 un pago con un cheque debitado no se anula', e like '%ya se debitó%', e);

  -- Dos E-Cheq para una factura.
  g2 := pg_temp.gasto(v_prov, 100000, '2026-12-02');
  p2 := pagos_registrar(jsonb_build_object('fecha', '2026-12-03', 'forma', 'E-Cheq', 'cuenta_id', v_banco,
          'cheques', jsonb_build_array(
            jsonb_build_object('numero', 'QA-2001', 'fecha_cobro', '2026-12-15', 'importe', 60000),
            jsonb_build_object('numero', 'QA-2002', 'fecha_cobro', '2026-12-30', 'importe', 40000))),
        jsonb_build_array(jsonb_build_object('gasto_id', g2)));
  select count(*) into n from cheques where pago_id = p2 and tipo = 'echeq_propio' and estado = 'entregado';
  insert into _r (caso, ok, detalle) values ('10 dos E-Cheq para una factura: Pagado, un pago de 100.000 con dos cheques',
    pg_temp.estado(g2) = 'Pagado' and (select importe from pagos where id = p2) = 100000 and n = 2, pg_temp.estado(g2) || ' / ' || n);

  -- Validaciones del cheque propio.
  g3 := pg_temp.gasto(v_prov, 30000, '2026-12-02');
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-03", "forma": "Cheque", "cuenta_id": "%s", "importe": 30000}'::jsonb,
       '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g3));
  insert into _r (caso, ok, detalle) values ('11 cheque propio sin cheques: rechazado', e like 'Cargá los cheques%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-03", "forma": "Cheque", "cuenta_id": "%s",
       "cheques": [{"numero": "QA-9", "fecha_cobro": "2026-12-20", "importe": 30000}]}'::jsonb, '[{"gasto_id": "%s"}]'::jsonb)$q$, v_caja, g3));
  insert into _r (caso, ok, detalle) values ('12 cheque propio desde una caja: rechazado', e like 'Con Cheque la plata sale de una cuenta de tipo banco%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-03", "forma": "Cheque", "cuenta_id": "%s",
       "cheques": [{"numero": "QA-1001", "fecha_cobro": "2026-12-20", "importe": 30000}]}'::jsonb, '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g3));
  insert into _r (caso, ok, detalle) values ('13 número repetido en la misma cuenta: rechazado', e like 'El cheque N° QA-1001 de QA Esc G6 Banco ya está cargado%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-03", "forma": "Cheque", "cuenta_id": "%s",
       "cheques": [{"numero": "QA-9", "fecha_cobro": "2026-12-20", "importe": 30000}, {"numero": "QA-9", "fecha_cobro": "2026-12-21", "importe": 1}]}'::jsonb,
       '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g3));
  insert into _r (caso, ok, detalle) values ('14 el mismo número dos veces en el pago: rechazado', e like 'El cheque N° QA-9 está dos veces%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-03", "forma": "Cheque", "cuenta_id": "%s",
       "cheques": [{"numero": "QA-9", "fecha_cobro": "2026-12-20", "importe": 100000}]}'::jsonb, '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g3));
  insert into _r (caso, ok, detalle) values ('15 cheque propio de más: rechazado (el sobrante es solo de terceros)', e like 'El importe supera lo que falta pagar%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-03", "forma": "Cheque", "cuenta_id": "%s",
       "cheques": [{"numero": "QA-9", "importe": 30000}]}'::jsonb, '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g3));
  insert into _r (caso, ok, detalle) values ('16 cheque sin fecha de cobro: rechazado', e like 'Poné la fecha de cobro%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-03", "forma": "Cheque", "cuenta_id": "%s",
       "cheques": [{"numero": "QA-9", "fecha_emision": "2026-12-25", "fecha_cobro": "2026-12-20", "importe": 30000}]}'::jsonb,
       '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g3));
  insert into _r (caso, ok, detalle) values ('17 cobro antes que la emisión: rechazado', e like 'La fecha de cobro del cheque N° QA-9 no puede ser anterior%', e);
  e := pg_temp.err(format($q$select gastos_guardar(p_fecha => '2026-12-02', p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01',
       p_proveedor_id => %L, p_monto => 1000, p_forma_pago => 'Cheque', p_observaciones => 'QA G6',
       p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G6"}'::jsonb,
       p_pago => '{"fecha_pago": "2026-12-02", "caja": "QA Esc G6 Banco", "cuenta_id": "%s"}'::jsonb)$q$, v_prov, v_banco));
  insert into _r (caso, ok, detalle) values ('18 «Ya está pagado» con cheque: rechazado (va por Registrar pago)', e like 'Con «Cheque» se paga desde Registrar pago%', e);

  -- Rechazo de un propio: revierte solo su importe, desde lo último aplicado.
  ga := pg_temp.gasto(v_prov, 50000, '2026-12-01', '[{"fecha": "2026-12-05", "importe": 50000}]'::jsonb);
  gb := pg_temp.gasto(v_prov, 50000, '2026-12-01', '[{"fecha": "2026-12-25", "importe": 50000}]'::jsonb);
  p3 := pagos_registrar(jsonb_build_object('fecha', '2026-12-03', 'forma', 'Cheque', 'cuenta_id', v_banco,
          'cheques', jsonb_build_array(
            jsonb_build_object('numero', 'QA-3001', 'fecha_cobro', '2026-12-20', 'importe', 60000),
            jsonb_build_object('numero', 'QA-3002', 'fecha_cobro', '2026-12-28', 'importe', 40000))),
        jsonb_build_array(jsonb_build_object('gasto_id', ga), jsonb_build_object('gasto_id', gb)));
  select id into c3b from cheques where pago_id = p3 and numero = 'QA-3002';
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, '  ')$q$, c3b));
  insert into _r (caso, ok, detalle) values ('19 rechazar sin motivo: rechazado', e like 'Contá por qué se rechazó%', e);
  j := cheques_marcar(c3b, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Sin fondos');
  insert into _r (caso, ok, detalle) values ('20 rechazo de un propio de 40.000: vuelve a deber lo último aplicado',
    pg_temp.estado(ga) = 'Pagado' and pg_temp.estado(gb) = 'Parcial' and pg_temp.pagado(gb) = 10000 and (j->>'revertido')::numeric = 40000,
    pg_temp.estado(ga) || ' / ' || pg_temp.estado(gb) || ' ' || pg_temp.pagado(gb) || ' / ' || j::text);
  insert into _r (caso, ok, detalle) values ('21 el pago sigue vivo y el otro cheque sigue entregado',
    (select anulado_en from pagos where id = p3) is null and pg_temp.est(c3b) = 'rechazado'
      and (select estado from cheques where pago_id = p3 and numero = 'QA-3001') = 'entregado', null);
  insert into _r (caso, ok, detalle) values ('22 la reversión queda como aplicación negativa con el cheque',
    exists (select 1 from gastos_pagos where pago_id = p3 and cheque_id = c3b and gasto_id = gb and monto = -40000), null);
  insert into _r (caso, ok, detalle) values ('23 el rechazo no deja saldo a favor ni mueve el banco',
    proveedores_saldo_favor(v_prov) = 0 and cuentas_saldo(v_banco, '2026-12-31') = 920000,
    proveedores_saldo_favor(v_prov) || ' / ' || cuentas_saldo(v_banco, '2026-12-31'));
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'rechazar', '{}'::jsonb, 'otra vez')$q$, c3b));
  insert into _r (caso, ok, detalle) values ('24 rechazar dos veces: rechazado', e like 'Solo se rechaza un cheque entregado%', e);
  perform pagos_anular(p3, 'QA G6 cheques mal hechos');
  select string_agg(numero || ':' || estado, ' ' order by numero) into e from cheques where pago_id = p3;
  insert into _r (caso, ok, detalle) values ('25 anular el pago: el propio entregado queda anulado, el rechazado sigue rechazado',
    e = 'QA-3001:anulado QA-3002:rechazado', e);
  insert into _r (caso, ok, detalle) values ('26 y los dos gastos vuelven a pendiente',
    pg_temp.estado(ga) = 'Pendiente de pago' and pg_temp.estado(gb) = 'Pendiente de pago', pg_temp.estado(ga) || ' / ' || pg_temp.estado(gb));
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-03", "forma": "Cheque", "cuenta_id": "%s",
       "cheques": [{"numero": "QA-3001", "fecha_cobro": "2026-12-20", "importe": 30000}]}'::jsonb, '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g3));
  insert into _r (caso, ok, detalle) values ('27 el número de un cheque anulado se puede volver a usar', e is null, e);

  -- ------------------------------------------------------------ cheques de terceros
  t1 := pg_temp.cartera('QA-T1', 100000);
  insert into _r (caso, ok, detalle) values ('28 cargar un cheque a la cartera: en cartera',
    pg_temp.est(t1) = 'en_cartera' and (select tipo from cheques where id = t1) = 'terceros', pg_temp.est(t1));
  g4 := pg_temp.gasto(v_otro, 80000, '2026-12-02');
  p4 := pg_temp.pagar_terceros(array[t1], array[g4]);
  insert into _r (caso, ok, detalle) values ('29 un cheque de terceros de 100.000 para una factura de 80.000: Pagado', pg_temp.estado(g4) = 'Pagado', pg_temp.estado(g4));
  insert into _r (caso, ok, detalle) values ('30 y quedan 20.000 a favor del proveedor', proveedores_saldo_favor(v_otro) = 20000, proveedores_saldo_favor(v_otro)::text);
  insert into _r (caso, ok, detalle) values ('31 el cheque queda endosado en ese pago, que no lleva cuenta',
    pg_temp.est(t1) = 'endosado' and (select pago_id from cheques where id = t1) = p4 and (select cuenta_id from pagos where id = p4) is null
      and (select importe from pagos where id = p4) = 100000, pg_temp.est(t1));
  e := pg_temp.err(format($q$select pg_temp.pagar_terceros(array[%L]::uuid[], array[%L]::uuid[])$q$, t1, g3));
  insert into _r (caso, ok, detalle) values ('32 un cheque endosado no se vuelve a endosar', e like 'El cheque N° QA-T1 ya no está en la cartera%', e);
  insert into _r (caso, ok, detalle) values ('33 endosar no mueve ningún banco', cuentas_saldo(v_banco2, '2026-12-31') = 500000, cuentas_saldo(v_banco2, '2026-12-31')::text);
  perform pagos_anular(p4, 'QA G6');
  insert into _r (caso, ok, detalle) values ('34 anular el pago devuelve el cheque a la cartera',
    pg_temp.est(t1) = 'en_cartera' and (select pago_id from cheques where id = t1) is null, pg_temp.est(t1));
  insert into _r (caso, ok, detalle) values ('35 el gasto vuelve a pendiente y no queda saldo a favor',
    pg_temp.estado(g4) = 'Pendiente de pago' and proveedores_saldo_favor(v_otro) = 0, pg_temp.estado(g4) || ' / ' || proveedores_saldo_favor(v_otro));

  -- Dos cheques de terceros para una factura; se rechaza uno.
  t2 := pg_temp.cartera('QA-T2', 30000);
  t3 := pg_temp.cartera('QA-T3', 50000);
  p5 := pg_temp.pagar_terceros(array[t2, t3], array[g4]);
  insert into _r (caso, ok, detalle) values ('36 dos cheques de terceros para una factura: Pagado, sin sobrante',
    pg_temp.estado(g4) = 'Pagado' and proveedores_saldo_favor(v_otro) = 0 and (select importe from pagos where id = p5) = 80000, pg_temp.estado(g4));
  j := cheques_marcar(t3, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Firma no coincide');
  insert into _r (caso, ok, detalle) values ('37 rechazo de un endosado de 50.000: la factura vuelve a deber 50.000',
    pg_temp.estado(g4) = 'Parcial' and pg_temp.pagado(g4) = 30000 and proveedores_saldo_favor(v_otro) = 0,
    pg_temp.estado(g4) || ' ' || pg_temp.pagado(g4) || ' / ' || proveedores_saldo_favor(v_otro));
  perform pagos_anular(p5, 'QA G6');
  insert into _r (caso, ok, detalle) values ('38 anular el pago después del rechazo: el bueno vuelve a la cartera y el rechazado sigue rechazado',
    pg_temp.est(t2) = 'en_cartera' and pg_temp.est(t3) = 'rechazado' and pg_temp.estado(g4) = 'Pendiente de pago',
    pg_temp.est(t2) || ' / ' || pg_temp.est(t3) || ' / ' || pg_temp.estado(g4));

  -- Varios gastos: el rechazo empieza por lo último aplicado (lo que vence después).
  gc := pg_temp.gasto(v_otro, 50000, '2026-12-01', '[{"fecha": "2026-12-05", "importe": 50000}]'::jsonb);
  gd := pg_temp.gasto(v_otro, 50000, '2026-12-01', '[{"fecha": "2026-12-25", "importe": 50000}]'::jsonb);
  t4 := pg_temp.cartera('QA-T4', 60000);
  t5 := pg_temp.cartera('QA-T5', 40000);
  p6 := pg_temp.pagar_terceros(array[t4, t5], array[gc, gd]);
  j := cheques_marcar(t5, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Sin fondos');
  insert into _r (caso, ok, detalle) values ('39 rechazo de 40.000 en un pago de dos gastos: vuelve primero lo que vence después',
    pg_temp.estado(gc) = 'Pagado' and pg_temp.estado(gd) = 'Parcial' and pg_temp.pagado(gd) = 10000,
    pg_temp.estado(gc) || ' / ' || pg_temp.estado(gd) || ' ' || pg_temp.pagado(gd));
  j := cheques_marcar(t4, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Sin fondos');
  insert into _r (caso, ok, detalle) values ('40 rechazo del otro (60.000): los dos quedan pendientes',
    pg_temp.estado(gc) = 'Pendiente de pago' and pg_temp.estado(gd) = 'Pendiente de pago' and (j->>'revertido')::numeric = 60000,
    pg_temp.estado(gc) || ' / ' || pg_temp.estado(gd) || ' / ' || j::text);
  insert into _r (caso, ok, detalle) values ('41 el gasto muestra la reversión del cheque',
    exists (select 1 from v_gastos_pagos where gasto_id = gd and cheque_id = t5 and monto = -40000 and cheque_numero = 'QA-T5'), null);

  -- Con sobrante: el rechazo se come primero lo que quedó a favor.
  ge := pg_temp.gasto(v_otro, 80000, '2026-12-02');
  t6 := pg_temp.cartera('QA-T6', 100000);
  perform pg_temp.pagar_terceros(array[t6], array[ge]);
  j := cheques_marcar(t6, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Sin fondos');
  insert into _r (caso, ok, detalle) values ('42 rechazo de 100.000 que había dejado 20.000 a favor: la factura vuelve a deber todo y no queda a favor',
    pg_temp.estado(ge) = 'Pendiente de pago' and proveedores_saldo_favor(v_otro) = 0 and (j->>'revertido')::numeric = 80000,
    pg_temp.estado(ge) || ' / ' || proveedores_saldo_favor(v_otro) || ' / ' || j::text);

  gf := pg_temp.gasto(v_otro, 80000, '2026-12-02');
  t7 := pg_temp.cartera('QA-T7', 50000);
  t8 := pg_temp.cartera('QA-T8', 50000);
  perform pg_temp.pagar_terceros(array[t7, t8], array[gf]);
  j := cheques_marcar(t8, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Sin fondos');
  insert into _r (caso, ok, detalle) values ('43 dos de 50.000 para 80.000 y se rechaza uno: la factura queda con 50.000 pagos y nada a favor',
    pg_temp.pagado(gf) = 50000 and proveedores_saldo_favor(v_otro) = 0,
    pg_temp.pagado(gf) || ' / ' || proveedores_saldo_favor(v_otro));

  -- El sobrante ya se usó en otro pago: primero se anula ese.
  gg := pg_temp.gasto(v_otro, 80000, '2026-12-02');
  gh := pg_temp.gasto(v_otro, 20000, '2026-12-02');
  t9 := pg_temp.cartera('QA-T9', 100000);
  perform pg_temp.pagar_terceros(array[t9], array[gg]);
  p10 := pagos_registrar(jsonb_build_object('fecha', '2026-12-05', 'forma', 'Saldo a favor'), jsonb_build_array(jsonb_build_object('gasto_id', gh)));
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Sin fondos')$q$, t9));
  insert into _r (caso, ok, detalle) values ('44 rechazo de un cheque cuyo sobrante ya se usó: pide anular primero ese pago',
    e like '%anulá primero ese pago%' and pg_temp.est(t9) = 'endosado', e);
  perform pagos_anular(p10, 'QA G6');
  j := cheques_marcar(t9, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Sin fondos');
  insert into _r (caso, ok, detalle) values ('45 anulado ese pago, el rechazo pasa',
    pg_temp.estado(gg) = 'Pendiente de pago' and proveedores_saldo_favor(v_otro) = 0, pg_temp.estado(gg) || ' / ' || proveedores_saldo_favor(v_otro));

  -- Depositar y rechazar un depositado.
  t10 := pg_temp.cartera('QA-T10', 70000);
  j := cheques_marcar(t10, 'depositar', jsonb_build_object('cuenta_id', v_banco2, 'fecha', '2026-12-08'));
  insert into _r (caso, ok, detalle) values ('46 depositado: suma al banco desde la fecha del depósito',
    cuentas_saldo(v_banco2, '2026-12-07') = 500000 and cuentas_saldo(v_banco2, '2026-12-08') = 570000,
    cuentas_saldo(v_banco2, '2026-12-07') || ' / ' || cuentas_saldo(v_banco2, '2026-12-08'));
  j := cheques_marcar(t10, 'rechazar', '{"fecha": "2026-12-10"}'::jsonb, 'Sin fondos');
  insert into _r (caso, ok, detalle) values ('47 rechazado después de depositarlo: resta en la fecha del rechazo, sin tocar el pasado',
    cuentas_saldo(v_banco2, '2026-12-09') = 570000 and cuentas_saldo(v_banco2, '2026-12-10') = 500000,
    cuentas_saldo(v_banco2, '2026-12-09') || ' / ' || cuentas_saldo(v_banco2, '2026-12-10'));
  select count(*) into n from cuentas_movimientos(v_banco2) m where m.documento = 'cheques' and m.documento_id = t10;
  insert into _r (caso, ok, detalle) values ('48 en los movimientos del banco: el depósito y el rechazo', n = 2, n::text);

  t11 := pg_temp.cartera('QA-T11', 10000);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'depositar', '{"cuenta_id": "%s", "fecha": "2026-12-08"}'::jsonb)$q$, t11, v_caja));
  insert into _r (caso, ok, detalle) values ('49 depositar en una caja: rechazado', e like 'Un cheque se deposita en una cuenta de banco%', e);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'depositar', '{"cuenta_id": "%s", "fecha": "2026-12-08"}'::jsonb)$q$, t9, v_banco2));
  insert into _r (caso, ok, detalle) values ('50 depositar uno que no está en la cartera: rechazado', e like 'El cheque N° QA-T9 ya no está en la cartera%', e);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'debitar', '{"fecha": "2026-12-08"}'::jsonb)$q$, t11));
  insert into _r (caso, ok, detalle) values ('51 un cheque de terceros no se debita', e like 'Solo un cheque propio se debita%', e);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'depositar', '{"cuenta_id": "%s", "fecha": "2099-01-01"}'::jsonb)$q$, t11, v_banco2));
  insert into _r (caso, ok, detalle) values ('52 fecha posterior a hoy: rechazado', e like 'La fecha no puede ser posterior a hoy%', e);
  j := cheques_marcar(t11, 'rechazar', '{}'::jsonb, 'Cuenta cerrada');
  insert into _r (caso, ok, detalle) values ('53 rechazar uno en cartera: solo cambia el estado', pg_temp.est(t11) = 'rechazado', pg_temp.est(t11));
  e := pg_temp.err(format($q$select pg_temp.pagar_terceros(array[%L]::uuid[], array[%L]::uuid[])$q$, t11, g3));
  insert into _r (caso, ok, detalle) values ('54 un rechazado no se endosa', e like 'El cheque N° QA-T11 ya no está en la cartera%', e);

  t12 := pg_temp.cartera('QA-T12', 10000);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'anular', '{}'::jsonb, null)$q$, t12));
  insert into _r (caso, ok, detalle) values ('55 anular sin motivo: rechazado', e like 'Contá por qué se anula%', e);
  perform cobros_anular((select cobro_id from cheques where id = t12), 'Cargado dos veces');
  insert into _r (caso, ok, detalle) values ('56 un cheque cargado por error en la cartera se anula con su cobro', pg_temp.est(t12) = 'anulado', pg_temp.est(t12));
  e := pg_temp.err($q$select pg_temp.cartera('QA-T10', 70000)$q$);
  insert into _r (caso, ok, detalle) values ('57 cargar dos veces el mismo cheque: rechazado', e like 'El cheque N° QA-T10 del Banco QA ya está cargado%', e);
  e := pg_temp.err($q$select pg_temp.cartera('QA-T12', 10000)$q$);
  insert into _r (caso, ok, detalle) values ('58 el de un cheque anulado se puede volver a cargar', e is null, e);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'anular', '{}'::jsonb, 'x')$q$, (select id from cheques where pago_id = p2 limit 1)));
  insert into _r (caso, ok, detalle) values ('59 un cheque propio se anula anulando el pago', e like 'Un cheque propio se anula anulando el pago%', e);
  e := pg_temp.err($q$select pg_temp.cartera('QA-T99', 0)$q$);
  insert into _r (caso, ok, detalle) values ('60 un cheque sin importe no se carga', e like 'El importe del cheque N° QA-T99 tiene que ser mayor que cero%', e);

  select count(*) into n from historial_cambios where tabla = 'cheques' and registro_id = t10::text;
  insert into _r (caso, ok, detalle) values ('61 cada cambio del cheque queda en el historial (alta, depósito, rechazo)', n = 3, n::text);
  insert into _r (caso, ok, detalle) values ('62 v_cheques trae el proveedor del pago y la cuenta del depósito',
    (select proveedor_nombre from v_cheques where id = t9) = 'QA G6 Otro' and (select deposito_cuenta_nombre from v_cheques where id = t10) = 'QA Esc G6 Banco 2', null);
end $$;

-- Sin permiso (qa-local): no ve ni gestiona cheques.
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$
declare
  e text;
begin
  insert into _r (caso, ok, detalle) values ('63 sin permiso: no ve los cheques', (select count(*) from cheques) = 0, null);
  e := pg_temp.err($q$select cheques_marcar(gen_random_uuid(), 'debitar', '{}'::jsonb)$q$);
  insert into _r (caso, ok, detalle) values ('64 sin permiso: no los marca', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select cobros_registrar('{}'::jsonb, '[]'::jsonb)$q$);
  insert into _r (caso, ok, detalle) values ('65 sin permiso: no carga a la cartera (no registra cobros)', e like 'No tenés permiso%', e);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
