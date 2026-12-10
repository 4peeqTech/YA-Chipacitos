-- Escenarios de Gastos y pagos G7: cobros a mano y cobros de FUDO.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g7.sql
--
-- Antes de aplicar la migración: "begin;" + 20261210160000_gastos_cobros.sql + este archivo sin su "begin;".
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role, anon;
grant usage on sequence _r_n_seq to authenticated, service_role, anon;
create temp table _ids (clave text primary key, id uuid);
grant all on _ids to authenticated;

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

create function pg_temp.id(p text) returns uuid language sql as $$ select id from _ids where clave = p $$;

insert into _r (caso, ok, detalle) values
  ('01 existe la forma «E-Cheq de terceros»', (select tipo from formas_pago where nombre = 'E-Cheq de terceros') = 'echeq_terceros', null),
  ('02 ya no está la carga provisoria a la cartera', to_regprocedure('public.cheques_cartera_cargar(jsonb)') is null, null);

-- Para la siembra de los medios de FUDO: YA! PARAGUAY con una caja y una sola cuenta de Mercado Pago de prueba.
update cajas set activo = false where tipo = 'mercado_pago' and unidad = 'YA! PARAGUAY';

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  v_banco uuid; v_caja uuid; v_mp uuid; v_cli uuid; v_prov uuid; g uuid; c1 uuid; c2 uuid; p uuid; e text; n int; s numeric; x record;
begin
  v_banco := cuentas_guardar(null, '{"nombre": "QA Esc G7 Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 1000000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_caja  := cuentas_guardar(null, '{"nombre": "QA Esc G7 Caja", "tipo": "efectivo", "unidad": "YA! PARAGUAY", "saldo_inicial": 100000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_mp    := cuentas_guardar(null, '{"nombre": "QA Esc G7 MP", "tipo": "mercado_pago", "unidad": "YA! PARAGUAY", "saldo_inicial": 0, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_cli   := clientes_alta_rapida('QA G7 Supermax', '30-99999990-1');
  v_prov  := proveedores_alta_rapida('QA G7 Prov', '20-99999993-0', '5.1.01.01');
  insert into _ids values ('banco', v_banco), ('caja', v_caja), ('mp', v_mp), ('cli', v_cli);

  -- ------------------------------------------------------------ cobros a mano
  -- Supermax paga con dos cheques: van a la cartera con su cobro.
  p := cobros_registrar(jsonb_build_object('fecha', '2026-12-09', 'cliente_id', v_cli, 'unidad', 'YA! FABRICA', 'forma', 'Cheque de terceros',
         'concepto', 'Factura 0001-123'),
       '[{"numero": "QA-C1", "banco": "Banco QA", "importe": 60000, "fecha_cobro": "2026-12-20"},
         {"numero": "QA-C2", "banco": "Banco QA", "librador": "Otro librador", "importe": 40000, "fecha_cobro": "2026-12-30"}]'::jsonb);
  insert into _ids values ('cobro_ch', p);
  select count(*) into n from cheques where cobro_id = p and estado = 'en_cartera' and tipo = 'terceros';
  insert into _r (caso, ok, detalle) values ('03 un cobro con dos cheques: los dos en la cartera con su cobro', n = 2, n::text);
  insert into _r (caso, ok, detalle) values ('04 el importe del cobro es la suma de los cheques y no lleva cuenta',
    (select importe = 100000 and cuenta_id is null from cobros where id = p), (select importe::text from cobros where id = p));
  insert into _r (caso, ok, detalle) values ('05 sin librador, el cheque toma el nombre y el CUIT del cliente',
    (select librador = 'QA G7 Supermax' and cuit_librador = '30-99999990-1' from cheques where numero = 'QA-C1')
      and (select librador from cheques where numero = 'QA-C2') = 'Otro librador', null);
  insert into _r (caso, ok, detalle) values ('06 v_cheques trae el cliente y la fecha del cobro',
    (select cliente_nombre = 'QA G7 Supermax' and cobro_fecha = date '2026-12-09' from v_cheques where numero = 'QA-C1'), null);
  select id into c1 from cheques where numero = 'QA-C1';
  select id into c2 from cheques where numero = 'QA-C2';
  insert into _ids values ('c1', c1), ('c2', c2);

  -- Los cheques del cobro están disponibles en Registrar pago.
  g := gastos_guardar(p_fecha => '2026-12-02', p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => v_prov,
    p_monto => 60000, p_forma_pago => 'Transferencia', p_observaciones => 'QA G7',
    p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G7"}'::jsonb);
  p := pagos_registrar(jsonb_build_object('fecha', '2026-12-10', 'forma', 'Cheque de terceros', 'cheque_ids', jsonb_build_array(c1)),
                       jsonb_build_array(jsonb_build_object('gasto_id', g)));
  insert into _r (caso, ok, detalle) values ('07 un cheque cobrado se usa para pagar: endosado y el gasto Pagado',
    (select estado from cheques where id = c1) = 'endosado' and (select estado from gastos where id = g) = 'Pagado', null);

  -- Anular el cobro con un cheque ya endosado: rechazado.
  e := pg_temp.err(format($q$select cobros_anular(%L, 'QA G7')$q$, pg_temp.id('cobro_ch')));
  insert into _r (caso, ok, detalle) values ('08 anular un cobro con un cheque ya endosado: rechazado', e like 'El cheque N° QA-C1 ya está endosado%', e);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'anular', '{}'::jsonb, 'x')$q$, c2));
  insert into _r (caso, ok, detalle) values ('09 un cheque de un cobro no se anula suelto', e like 'Ese cheque entró con un cobro%', e);

  -- Transferencia: suma a la cuenta en su fecha.
  p := cobros_registrar(jsonb_build_object('fecha', '2026-12-08', 'cliente_id', v_cli, 'unidad', 'YA! FABRICA', 'forma', 'Transferencia',
         'cuenta_id', v_banco, 'importe', 250000, 'concepto', 'Pedido mayorista'), '[]'::jsonb);
  insert into _ids values ('cobro_tr', p);
  insert into _r (caso, ok, detalle) values ('10 una transferencia cobrada suma a la cuenta desde su fecha',
    cuentas_saldo(v_banco, '2026-12-07') = 1000000 and cuentas_saldo(v_banco, '2026-12-08') = 1250000,
    cuentas_saldo(v_banco, '2026-12-07') || ' / ' || cuentas_saldo(v_banco, '2026-12-08'));
  insert into _r (caso, ok, detalle) values ('11 y aparece en los movimientos con el cliente',
    exists (select 1 from cuentas_movimientos(v_banco) m where m.documento = 'cobros' and m.documento_id = p and m.importe = 250000
            and m.descripcion like 'Cobro de QA G7 Supermax%'), null);
  perform cobros_anular(p, 'QA G7 cargado dos veces');
  insert into _r (caso, ok, detalle) values ('12 anular la transferencia: la cuenta vuelve y el cobro queda anulado con su motivo',
    cuentas_saldo(v_banco, '2026-12-31') = 1000000 and (select anulado_motivo from cobros where id = p) = 'QA G7 cargado dos veces',
    cuentas_saldo(v_banco, '2026-12-31')::text);
  e := pg_temp.err(format($q$select cobros_anular(%L, 'otra vez')$q$, p));
  insert into _r (caso, ok, detalle) values ('13 anular dos veces: rechazado', e like 'Ese cobro ya está anulado%', e);

  -- Validaciones.
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2026-12-08", "cliente_id": "%s", "unidad": "YA! FABRICA", "forma": "Efectivo",
       "cuenta_id": "%s", "importe": 100}'::jsonb, '[]'::jsonb)$q$, v_cli, v_banco));
  insert into _r (caso, ok, detalle) values ('14 efectivo a un banco: rechazado', e like 'Con Efectivo la plata entra a una cuenta de tipo efectivo%', e);
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2026-12-08", "cliente_id": "%s", "unidad": "YA! FABRICA", "forma": "Transferencia",
       "cuenta_id": "%s", "importe": 0}'::jsonb, '[]'::jsonb)$q$, v_cli, v_banco));
  insert into _r (caso, ok, detalle) values ('15 importe en cero: rechazado', e like 'El importe tiene que ser mayor que cero%', e);
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2026-12-08", "cliente_id": "%s", "unidad": "YA! FABRICA", "forma": "Cheque de terceros"}'::jsonb,
       '[]'::jsonb)$q$, v_cli));
  insert into _r (caso, ok, detalle) values ('16 cobro con cheque sin cheques: rechazado', e like 'Cargá los cheques%', e);
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2026-12-08", "unidad": "YA! FABRICA", "forma": "Transferencia",
       "cuenta_id": "%s", "importe": 100}'::jsonb, '[]'::jsonb)$q$, v_banco));
  insert into _r (caso, ok, detalle) values ('17 sin cliente: rechazado', e like 'Elegí el cliente%', e);
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2026-12-08", "cliente_id": "%s", "unidad": "NO EXISTE", "forma": "Transferencia",
       "cuenta_id": "%s", "importe": 100}'::jsonb, '[]'::jsonb)$q$, v_cli, v_banco));
  insert into _r (caso, ok, detalle) values ('18 unidad que no existe: rechazado', e like 'Elegí la unidad%', e);
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2099-01-01", "cliente_id": "%s", "unidad": "YA! FABRICA", "forma": "Transferencia",
       "cuenta_id": "%s", "importe": 100}'::jsonb, '[]'::jsonb)$q$, v_cli, v_banco));
  insert into _r (caso, ok, detalle) values ('19 fecha posterior a hoy: rechazado', e like 'La fecha no puede ser posterior a hoy%', e);
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2026-12-08", "cliente_id": "%s", "unidad": "YA! FABRICA", "forma": "Cheque de terceros"}'::jsonb,
       '[{"numero": "QA-C2", "banco": "banco qa", "importe": 5, "fecha_cobro": "2026-12-20"}]'::jsonb)$q$, v_cli));
  insert into _r (caso, ok, detalle) values ('20 un cheque que ya está cargado: rechazado', e like 'El cheque N° QA-C2 del banco qa ya está cargado%', e);
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2026-12-08", "cliente_id": "%s", "unidad": "YA! FABRICA", "forma": "Pago a cuenta"}'::jsonb,
       '[]'::jsonb)$q$, v_cli));
  insert into _r (caso, ok, detalle) values ('21 una forma que no es de cobro: rechazado', e like 'Elegí cómo se cobró%', e);

  -- Anular un cobro con un E-Cheq que sigue en la cartera: el cheque queda anulado.
  p := cobros_registrar(jsonb_build_object('fecha', '2026-12-09', 'cliente_id', v_cli, 'unidad', 'YA! FABRICA', 'forma', 'E-Cheq de terceros'),
       '[{"numero": "QA-E1", "banco": "Banco QA", "importe": 30000, "fecha_cobro": "2026-12-20"}]'::jsonb);
  insert into _r (caso, ok, detalle) values ('22 con E-Cheq de terceros el cheque es echeq_terceros',
    (select tipo from cheques where numero = 'QA-E1') = 'echeq_terceros', null);
  perform cobros_anular(p, 'QA G7 E-Cheq mal cargado');
  insert into _r (caso, ok, detalle) values ('23 anular un cobro con su cheque en la cartera: el cheque queda anulado',
    (select estado from cheques where numero = 'QA-E1') = 'anulado', (select estado from cheques where numero = 'QA-E1'));
end $$;

-- ------------------------------------------------------------ cobros de FUDO
-- fudo_cobros_aplicar la llama solo el servidor (service role): como postgres.
select pg_temp.yo();
update locales_config set caja_default = 'QA Esc G7 Caja' where sucursal = 'YA! PARAGUAY';
delete from fudo_cobros_dia where local = 'YA! PARAGUAY';
delete from cuentas_medios_fudo where local = 'YA! PARAGUAY';

select fudo_cobros_aplicar('YA! PARAGUAY', '2026-12-01', '2026-12-01',
  '[{"fecha": "2026-12-01", "caja_fudo": "", "medio": "Efectivo", "importe": 3000}]'::jsonb, 'script');
select fudo_cobros_aplicar('YA! PARAGUAY', '2026-12-08', '2026-12-08',
  '[{"fecha": "2026-12-08", "caja_fudo": "", "medio": "Efectivo", "importe": 10000},
    {"fecha": "2026-12-08", "caja_fudo": "", "medio": "Mercado Pago", "importe": 5000},
    {"fecha": "2026-12-08", "caja_fudo": "", "medio": "Tarjeta de Crédito", "importe": 7000},
    {"fecha": "2026-12-08", "caja_fudo": "", "medio": "Cuenta DNI", "importe": 2000}]'::jsonb, 'script');

insert into _r (caso, ok, detalle) values
  ('24 siembra: Efectivo a la caja del local, Mercado Pago a su cuenta MP, la tarjeta no suma, lo nuevo sin mapear',
   (select string_agg(medio || ':' || coalesce(c.nombre, '-') || ':' || no_suma, ' ' order by medio)
    from cuentas_medios_fudo m left join cajas c on c.id = m.cuenta_id where m.local = 'YA! PARAGUAY')
     = 'Cuenta DNI:-:false Efectivo:QA Esc G7 Caja:false Mercado Pago:QA Esc G7 MP:false Tarjeta de Crédito:-:true',
   (select string_agg(medio || ':' || coalesce(c.nombre, '-') || ':' || no_suma, ' ' order by medio)
    from cuentas_medios_fudo m left join cajas c on c.id = m.cuenta_id where m.local = 'YA! PARAGUAY'));

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
insert into _r (caso, ok, detalle) values
  ('25 el efectivo de Fudo suma a la caja y Mercado Pago a su cuenta, en su día',
   cuentas_saldo(pg_temp.id('caja'), '2026-12-07') = 103000 and cuentas_saldo(pg_temp.id('caja'), '2026-12-08') = 113000
     and cuentas_saldo(pg_temp.id('mp'), '2026-12-08') = 5000,
   cuentas_saldo(pg_temp.id('caja'), '2026-12-07') || ' / ' || cuentas_saldo(pg_temp.id('caja'), '2026-12-08') || ' / ' || cuentas_saldo(pg_temp.id('mp'), '2026-12-08')),
  ('26 un medio sin mapear no suma y aparece en el aviso (la tarjeta no)',
   (select string_agg(medio, ',') from cuentas_fudo_sin_mapear() where local = 'YA! PARAGUAY') = 'Cuenta DNI',
   (select string_agg(medio || ' ' || importe, ',') from cuentas_fudo_sin_mapear() where local = 'YA! PARAGUAY'));

select pg_temp.yo();
select fudo_cobros_aplicar('YA! PARAGUAY', '2026-12-08', '2026-12-08',
  '[{"fecha": "2026-12-08", "caja_fudo": "", "medio": "Efectivo", "importe": 12000}]'::jsonb, 'script');
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
insert into _r (caso, ok, detalle) values
  ('27 reimportar el mismo día reemplaza (no duplica) y no toca los otros días',
   cuentas_saldo(pg_temp.id('caja'), '2026-12-08') = 115000
     and (select count(*) from fudo_cobros_dia where local = 'YA! PARAGUAY' and fecha = '2026-12-08') = 1,
   cuentas_saldo(pg_temp.id('caja'), '2026-12-08')::text),
  ('28 cada importación queda en el log',
   (select count(*) from fudo_cobros_sync where local = 'YA! PARAGUAY' and ok and origen = 'script') >= 3, null);

-- Mapear el medio después: desde ahí suma.
do $$
begin
  perform pg_temp.yo();
  perform fudo_cobros_aplicar('YA! PARAGUAY', '2026-12-09', '2026-12-09',
    '[{"fecha": "2026-12-09", "caja_fudo": "", "medio": "Cuenta DNI", "importe": 2000}]'::jsonb, 'script');
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  perform cuentas_medios_fudo_guardar((select id from cuentas_medios_fudo where local = 'YA! PARAGUAY' and medio = 'Cuenta DNI'), pg_temp.id('banco'), false);
end $$;
insert into _r (caso, ok, detalle) values
  ('29 mapear un medio después hace que sume',
   cuentas_saldo(pg_temp.id('banco'), '2026-12-31') = 1002000
     and not exists (select 1 from cuentas_fudo_sin_mapear() where local = 'YA! PARAGUAY'),
   cuentas_saldo(pg_temp.id('banco'), '2026-12-31')::text),
  ('30 el mapeo guarda historial',
   exists (select 1 from historial_cambios where tabla = 'cuentas_medios_fudo'), null);

select pg_temp.yo();
insert into _r (caso, ok, detalle) values
  ('31 filas fuera del rango: rechazado',
   pg_temp.err($q$select fudo_cobros_aplicar('YA! PARAGUAY', '2026-12-08', '2026-12-08', '[{"fecha": "2026-12-09", "medio": "Efectivo", "importe": 1}]'::jsonb, 'script')$q$)
     like 'Una fila de cobros de Fudo está fuera del rango%', null),
  ('32 un local que no usa Fudo: rechazado',
   pg_temp.err($q$select fudo_cobros_aplicar('NO EXISTE', '2026-12-08', '2026-12-08', '[]'::jsonb, 'script')$q$) like 'NO EXISTE no usa Fudo%', null);

-- Sin permiso.
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$
declare
  e text;
begin
  e := pg_temp.err(format($q$select cobros_registrar('{"fecha": "2026-12-08", "cliente_id": "%s", "unidad": "YA! FABRICA", "forma": "Transferencia",
       "cuenta_id": "%s", "importe": 100}'::jsonb, '[]'::jsonb)$q$, pg_temp.id('cli'), pg_temp.id('banco')));
  insert into _r (caso, ok, detalle) values ('33 sin permiso: no registra cobros', e like 'No tenés permiso%', e);
  e := pg_temp.err(format($q$select cobros_anular(%L, 'x')$q$, pg_temp.id('cobro_ch')));
  insert into _r (caso, ok, detalle) values ('34 sin permiso: no anula cobros', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select * from cuentas_fudo_sin_mapear()$q$);
  insert into _r (caso, ok, detalle) values ('35 sin permiso: no ve los medios sin mapear', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select fudo_cobros_aplicar('YA! PARAGUAY', '2026-12-08', '2026-12-08', '[]'::jsonb, 'script')$q$);
  insert into _r (caso, ok, detalle) values ('36 un usuario no llama fudo_cobros_aplicar (solo el servidor)', e like 'permission denied%', e);
  insert into _r (caso, ok, detalle) values ('37 sin permiso: no ve cobros ni cobros de Fudo',
    (select count(*) from cobros) = 0 and (select count(*) from fudo_cobros_dia) = 0, null);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
