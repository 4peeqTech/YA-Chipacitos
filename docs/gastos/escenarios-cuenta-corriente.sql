-- Escenarios: cuenta corriente de clientes (20261214100000).
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-cuenta-corriente.sql
--
-- Antes de aplicar la migración: "begin;" + la migración + este archivo sin su "begin;".
-- Usuario: qa-admin 37794588-426a-4699-85df-889b6b828e07.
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

create function pg_temp.venta(p_pid text, p_cli text, p_tipo text, p_num int, p_total numeric, p_contado boolean default false,
  p_anulada boolean default false, p_ref_tipo text default null, p_ref_num int default null, p_fecha text default '2026-12-01T15:00:00Z', p_saldo numeric default null)
returns jsonb language sql as $$
  select jsonb_build_object('posberry_id', p_pid, 'cliente_posberry_id', p_cli, 'tipo', p_tipo, 'punto_venta', 8, 'numero', p_num,
    'fecha_hora', p_fecha, 'total', p_total, 'neto', round(p_total / 1.21, 2), 'impuestos', p_total - round(p_total / 1.21, 2),
    'contado', p_contado, 'anulada', p_anulada, 'nc_ref_tipo', p_ref_tipo, 'nc_ref_numero', p_ref_num, 'saldo_posberry', case when p_contado then null else coalesce(p_saldo, p_total) end, 'actualizado', now());
$$;

do $$
declare
  c1 constant text := '11111111-1111-4111-8111-111111111111';
  c2 constant text := '22222222-2222-4222-8222-222222222222';
  c3 constant text := '33333333-3333-4333-8333-333333333333';
  v_c1 uuid; v_c2 uuid; v_previo uuid; v_banco uuid; v_cob1 uuid; v_cob2 uuid; r jsonb; x record; n int; v_err text;
  f_fca uuid; f_fcb uuid; f_psp uuid; f_cdo uuid; f_nca uuid; f_ncb uuid;
begin
  -- Un cliente que ya existía en YA! (cargado en Cobros), con el mismo CUIT que uno de Posberry.
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  v_previo := clientes_alta_rapida('QA CC Cliente previo', '30-71234567-1');
  v_banco := cuentas_guardar(null, '{"nombre": "QA CC Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 0, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  perform set_config('role', 'postgres', true);

  r := posberry_clientes_aplicar(jsonb_build_array(
    jsonb_build_object('posberry_id', c1, 'codigo', '900', 'razon_social', 'QA CC SUPERMERCADO ', 'cuit', '30712345671', 'condicion_iva', 'Responsable Inscripto', 'credito', true, 'limite_credito', 150000, 'activo', true),
    jsonb_build_object('posberry_id', c2, 'codigo', '901', 'razon_social', 'Suc. QA CC', 'cuit', '', 'credito', true, 'activo', true),
    jsonb_build_object('posberry_id', c3, 'codigo', '902', 'razon_social', 'QA CC SUPERMERCADO', 'cuit', '20111111112', 'activo', true)));
  select id into v_c1 from clientes where posberry_id = c1::uuid;
  select id into v_c2 from clientes where posberry_id = c2::uuid;
  insert into _r (caso, ok, detalle) values ('01 el cliente de Posberry se une por CUIT al que ya existía', v_c1 = v_previo, r::text);
  insert into _r (caso, ok, detalle) values ('02 la sucursal queda marcada', (select es_sucursal from clientes where id = v_c2), '');
  select nombre into x from clientes where posberry_id = c3::uuid;
  insert into _r (caso, ok, detalle) values ('03 un nombre repetido va con el código', x.nombre = 'QA CC SUPERMERCADO (902)', x.nombre);

  r := posberry_ventas_aplicar(jsonb_build_array(
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000001', c1, 'FCA', 101, 100000, p_fecha => '2026-10-01T15:00:00Z'),
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000002', c1, 'FCB', 102, 50000, p_saldo => 45000),
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000003', c1, 'PSP', 103, 30000),
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000004', c1, 'FCA', 104, 20000, true),
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000005', c1, 'NCA', 5, 10000, false, false, 'FCA', 101),
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000006', c1, 'NCB', 6, 5000, true, false, 'FCB', 102),
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000007', '99999999-9999-4999-8999-999999999999', 'FCA', 107, 1000)));
  insert into _r (caso, ok, detalle) values ('04 importa 6 comprobantes y avisa el cliente que falta',
    (r->>'nuevas')::int = 6 and r->'clientes_faltantes' ? '99999999-9999-4999-8999-999999999999', r::text);
  select id into f_fca from facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000001';
  select id into f_fcb from facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000002';
  select id into f_psp from facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000003';
  select id into f_cdo from facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000004';
  select id into f_nca from facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000005';
  select id into f_ncb from facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000006';
  insert into _r (caso, ok, detalle) values ('05 las NC quedan atadas a su factura',
    (select nc_de from facturas_venta where id = f_nca) = f_fca and (select nc_de from facturas_venta where id = f_ncb) = f_fcb, '');

  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  insert into _r (caso, ok, detalle) values ('06 la de contado no suma; la FCB va por el saldo de Posberry (ya neto de la NC de contado); la NC a crédito queda a favor',
    (select pendiente from v_facturas_venta where id = f_cdo) = 0 and (select pendiente from v_facturas_venta where id = f_fcb) = 45000
    and (select pendiente from v_facturas_venta where id = f_nca) = -10000,
    (select string_agg(tipo || ' ' || pendiente, ', ' order by numero) from v_facturas_venta where cliente_id = v_c1));
  select * into x from v_clientes_cc where id = v_c1;
  insert into _r (caso, ok, detalle) values ('07 saldo del cliente: 100.000 + 45.000 + 30.000 − 10.000 = 165.000; +60 días = 100.000',
    x.pendiente = 165000 and x.saldo = 165000 and x.d61 = 100000 and x.limite_credito = 150000,
    x.pendiente || ' / +60 ' || x.d61);

  -- Cobro de 90.000 que cancela la FCA con la NC.
  v_cob1 := cobros_registrar_y_aplicar(
    jsonb_build_object('fecha', '2026-12-10', 'cliente_id', v_c1, 'unidad', 'YA! FABRICA', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 90000),
    '[]'::jsonb,
    jsonb_build_array(jsonb_build_object('factura_id', f_nca, 'monto', -10000), jsonb_build_object('factura_id', f_fca, 'monto', 100000)));
  insert into _r (caso, ok, detalle) values ('08 un cobro de 90.000 cancela la FCA de 100.000 con la NC de 10.000',
    (select pendiente from v_facturas_venta where id = f_fca) = 0 and (select pendiente from v_facturas_venta where id = f_nca) = 0
    and (select saldo from v_clientes_cc where id = v_c1) = 75000, (select saldo from v_clientes_cc where id = v_c1)::text);

  -- Cobro de 50.000 aplicado al presupuesto: sobran 20.000 a cuenta.
  v_cob2 := cobros_registrar_y_aplicar(
    jsonb_build_object('fecha', '2026-12-11', 'cliente_id', v_c1, 'unidad', 'YA! FABRICA', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 50000),
    '[]'::jsonb, jsonb_build_array(jsonb_build_object('factura_id', f_psp, 'monto', 30000)));
  select * into x from v_clientes_cc where id = v_c1;
  insert into _r (caso, ok, detalle) values ('09 lo que sobra queda a cuenta: pendiente 45.000, a cuenta 20.000, saldo 25.000',
    x.pendiente = 45000 and x.a_cuenta = 20000 and x.saldo = 25000, x.pendiente || ' / ' || x.a_cuenta || ' / ' || x.saldo);

  -- Aplicar después lo que estaba a cuenta.
  perform cobros_aplicar(v_cob2, jsonb_build_array(jsonb_build_object('factura_id', f_fcb, 'monto', 20000)));
  select * into x from v_clientes_cc where id = v_c1;
  insert into _r (caso, ok, detalle) values ('10 lo que estaba a cuenta se aplica a la FCB',
    x.a_cuenta = 0 and (select pendiente from v_facturas_venta where id = f_fcb) = 25000 and x.saldo = 25000, x.a_cuenta || ' / ' || x.saldo);

  -- No se puede aplicar más de lo cobrado ni más de lo que debe la factura.
  begin
    perform cobros_aplicar(v_cob2, jsonb_build_array(jsonb_build_object('factura_id', f_fcb, 'monto', 1000)));
    v_err := 'no falló';
  exception when others then v_err := sqlerrm; end;
  insert into _r (caso, ok, detalle) values ('11 no se aplica más de lo cobrado', v_err like 'Lo que se aplica%', v_err);
  begin
    perform cobros_registrar_y_aplicar(
      jsonb_build_object('fecha', '2026-12-11', 'cliente_id', v_c1, 'unidad', 'YA! FABRICA', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 99999),
      '[]'::jsonb, jsonb_build_array(jsonb_build_object('factura_id', f_fcb, 'monto', 30000)));
    v_err := 'no falló';
  exception when others then v_err := sqlerrm; end;
  insert into _r (caso, ok, detalle) values ('12 no se aplica más de lo que le queda a la factura (y no queda el cobro)',
    v_err like 'A FCB 102 le quedan%' and (select count(*) from cobros where cliente_id = v_c1 and anulado_en is null) = 2, v_err);
  begin
    perform cobros_registrar_y_aplicar(
      jsonb_build_object('fecha', '2026-12-11', 'cliente_id', v_c2, 'unidad', 'YA! FABRICA', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 1000),
      '[]'::jsonb, jsonb_build_array(jsonb_build_object('factura_id', f_fcb, 'monto', 1000)));
    v_err := 'no falló';
  exception when others then v_err := sqlerrm; end;
  insert into _r (caso, ok, detalle) values ('13 no se aplica a la factura de otro cliente', v_err like '%es de otro cliente%', v_err);
  begin
    perform cobros_aplicar(v_cob2, jsonb_build_array(jsonb_build_object('factura_id', f_cdo, 'monto', 1)));
    v_err := 'no falló';
  exception when others then v_err := sqlerrm; end;
  insert into _r (caso, ok, detalle) values ('14 una factura de contado no se cobra', v_err like '%no tiene nada pendiente%', v_err);

  -- Se anula en Posberry el presupuesto que tenía 30.000 aplicados: quedan a cuenta, con aviso.
  perform set_config('role', 'postgres', true);
  r := posberry_ventas_aplicar(jsonb_build_array(pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000003', c1, 'PSP', 103, 30000, false, true)));
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  select * into x from v_clientes_cc where id = v_c1;
  insert into _r (caso, ok, detalle) values ('15 anulada en Posberry: sale de lo pendiente, lo aplicado queda a cuenta y hay aviso',
    x.pendiente = 25000 and x.a_cuenta = 30000 and x.saldo = -5000
    and (select aviso from facturas_venta where id = f_psp) like 'Se anuló en Posberry%', x.pendiente || ' / ' || x.a_cuenta || ' / ' || x.saldo);

  -- Volver a importar lo mismo no duplica.
  perform set_config('role', 'postgres', true);
  r := posberry_ventas_aplicar(jsonb_build_array(
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000001', c1, 'FCA', 101, 100000, p_fecha => '2026-10-01T15:00:00Z'),
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000002', c1, 'FCB', 102, 50000, p_saldo => 45000)));
  insert into _r (caso, ok, detalle) values ('16 reimportar no duplica y no toca lo aplicado',
    (select count(*) from facturas_venta where cliente_id = v_c1) = 6 and (r->>'nuevas')::int = 0
    and (select pendiente from v_facturas_venta v where v.id = f_fca) = 0, r::text);

  -- Quitar una aplicación: vuelve a quedar a cuenta.
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  perform cobros_quitar_aplicacion((select id from cobros_aplicaciones where cobro_id = v_cob2 and factura_id = f_fcb));
  insert into _r (caso, ok, detalle) values ('17 quitar una aplicación la devuelve a cuenta',
    (select a_cuenta from v_clientes_cc where id = v_c1) = 50000, (select a_cuenta from v_clientes_cc where id = v_c1)::text);

  -- Anular el cobro: sus aplicaciones dejan de contar.
  perform cobros_anular(v_cob1, 'QA CC prueba');
  insert into _r (caso, ok, detalle) values ('18 un cobro anulado deja de cancelar sus facturas',
    (select pendiente from v_facturas_venta where id = f_fca) = 100000 and (select pendiente from v_facturas_venta where id = f_nca) = -10000, '');

  -- Una factura cobrada en parte en Posberry: lo pendiente es lo que Posberry dice que falta.
  perform set_config('role', 'postgres', true);
  r := posberry_ventas_aplicar(jsonb_build_array(
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000008', c3, 'FCA', 108, 40000, p_saldo => 15000)));
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  select pendiente, cobrado_posberry into x from v_facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000008';
  insert into _r (caso, ok, detalle) values ('21 lo cobrado en Posberry cuenta: de 40.000 quedan 15.000',
    x.pendiente = 15000 and x.cobrado_posberry = 25000, x.pendiente || ' / ' || x.cobrado_posberry);

  -- QA 15-12: un duplicado inactivo de Posberry con el mismo CUIT no se une (ni desactiva) al que ya existía.
  v_previo := clientes_alta_rapida('QA CC Previo activo', '20-22222222-3');
  perform set_config('role', 'postgres', true);
  r := posberry_clientes_aplicar(jsonb_build_array(
    jsonb_build_object('posberry_id', '44444444-4444-4444-8444-444444444444', 'razon_social', 'QA CC Viejo inactivo', 'cuit', '20222222223', 'activo', false)));
  insert into _r (caso, ok, detalle) values ('22 un inactivo de Posberry no se une por CUIT al que ya existía',
    (select activo and posberry_id is null from clientes where id = v_previo), r::text);

  -- Una venta sin fecha no frena la tanda.
  r := posberry_ventas_aplicar(jsonb_build_array(
    jsonb_build_object('posberry_id', 'aaaaaaaa-0000-4000-8000-000000000009', 'cliente_posberry_id', c3, 'tipo', 'FCA', 'numero', 109, 'total', 500, 'fecha_hora', null),
    pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000010', c3, 'FCA', 110, 700)));
  insert into _r (caso, ok, detalle) values ('23 una venta sin fecha se saltea y la otra entra', (r->>'nuevas')::int = 1, r::text);

  -- Cobrada en los dos lados: se aplica un cobro acá y Posberry después la da por cobrada.
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  perform cobros_registrar_y_aplicar(
    jsonb_build_object('fecha', '2026-12-11', 'cliente_id', (select id from clientes where posberry_id = c3::uuid), 'unidad', 'YA! FABRICA',
                       'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 15000),
    '[]'::jsonb, jsonb_build_array(jsonb_build_object('factura_id', (select id from facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000008'), 'monto', 15000)));
  perform set_config('role', 'postgres', true);
  r := posberry_ventas_aplicar(jsonb_build_array(pg_temp.venta('aaaaaaaa-0000-4000-8000-000000000008', c3, 'FCA', 108, 40000, p_saldo => 0)));
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  select pendiente, aviso into x from v_facturas_venta where posberry_id = 'aaaaaaaa-0000-4000-8000-000000000008';
  insert into _r (caso, ok, detalle) values ('24 cobrada en los dos lados: queda en negativo y con aviso',
    x.pendiente = -15000 and x.aviso like 'Posberry la da por cobrada%', x.pendiente || ' / ' || coalesce(x.aviso, 'sin aviso'));

  -- Sin permiso no se ve nada ni se cobra.
  perform pg_temp.como('00000000-0000-4000-8000-0000000000ff');
  insert into _r (caso, ok, detalle) values ('19 sin permiso no se ven saldos ni facturas',
    (select count(*) from v_clientes_cc) = 0 and (select count(*) from v_facturas_venta) = 0 and (select count(*) from facturas_venta) = 0, '');
  begin
    perform cobros_aplicar(v_cob2, '[]'::jsonb);
    v_err := 'no falló';
  exception when others then v_err := sqlerrm; end;
  insert into _r (caso, ok, detalle) values ('20 sin permiso no se aplican cobros', v_err like 'No tenés permiso%', v_err);
  perform set_config('role', 'postgres', true);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
