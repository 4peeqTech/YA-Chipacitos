-- Escenarios de Gastos y pagos G4: cuentas con saldo, movimientos y ajustes.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh -f docs/gastos/escenarios-g4.sql
--
-- Desde G5 (20261210120000) los pagos son documentos: este archivo corre sobre ese modelo.
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60 (sin tesorería).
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

-- Datos de la migración (como postgres).
insert into _r (caso, ok, detalle) values
  ('01 «Mixto» ya no existe', not exists (select 1 from formas_pago where nombre = 'Mixto')
     and not exists (select 1 from pagos where forma_pago = 'Mixto'), null),
  ('02 todas las formas tienen tipo', not exists (select 1 from formas_pago where tipo is null),
     (select string_agg(nombre, ', ') from formas_pago where tipo is null)),
  ('03 Cta. Cte. y Tarj. Débito están como formas',
     (select tipo from formas_pago where nombre = 'Cta. Cte.') = 'cta_cte'
       and (select tipo from formas_pago where nombre = 'Tarj. Débito') = 'transferencia', null),
  ('04 las cajas actuales son efectivo y toman la unidad de caja_default',
     not exists (select 1 from cajas where tipo is null)
       and (select unidad from cajas where nombre = 'Paraguay') = 'YA! PARAGUAY'
       and (select unidad from cajas where nombre = 'YA! FABRICA') = 'YA! FABRICA',
     (select string_agg(nombre || '→' || coalesce(unidad, '—'), ', ') from cajas));

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  v_banco uuid; v_caja_l uuid; v_caja_f uuid; v_sin uuid;
  v_prov uuid; v_g uuid; v_mov uuid; v_rend uuid; v_aj uuid; e text; s numeric; x record; n int;
begin
  -- Cuentas de prueba: banco con saldo inicial 100.000 al 01/12, caja de local 50.000, caja de fábrica 0, una sin saldo.
  v_banco  := cuentas_guardar(null, '{"nombre": "QA Esc Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 100000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_caja_l := cuentas_guardar(null, '{"nombre": "QA Esc Caja local", "tipo": "efectivo", "unidad": "YA! PARAGUAY", "saldo_inicial": 50000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_caja_f := cuentas_guardar(null, '{"nombre": "QA Esc Caja fábrica", "tipo": "efectivo", "unidad": "YA! FABRICA", "saldo_inicial": 0, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_sin    := cuentas_guardar(null, '{"nombre": "QA Esc Sin saldo", "tipo": "mercado_pago", "unidad": "YA! FABRICA"}'::jsonb);

  insert into _r (caso, ok, detalle) values ('05 cuenta sin saldo inicial: saldo null', cuentas_saldo(v_sin, '2026-12-31') is null, cuentas_saldo(v_sin, '2026-12-31')::text);

  e := pg_temp.err($q$select cuentas_guardar(null, '{"nombre": "QA Esc Sin fecha", "tipo": "banco", "saldo_inicial": 10}'::jsonb)$q$);
  insert into _r (caso, ok, detalle) values ('06 saldo inicial sin fecha: rechazado', e like 'Poné la fecha del saldo inicial%', e);

  -- Movimiento que entra al banco: 30.000 desde la caja del local.
  v_mov := movimientos_registrar('2026-12-02', v_caja_l, v_banco, 30000, 'deposito', 'QA G4 depósito');

  -- Pagos de un gasto: 20.000 por transferencia el 03/12, 5.000 el 30/11 (antes del saldo inicial),
  -- 7.000 con cheque y 8.000 en cta. cte. (no mueven cuenta), 9.000 anulado.
  v_prov := proveedores_alta_rapida('QA Esc Prov', '20-99999991-4', '5.1.01.01');
  v_g := gastos_guardar(null, '2026-11-28', 'YA! FABRICA', '5.1.01.01', v_prov, 100000, 'Transferencia', 'QA G4',
    null, null, '{"tipo": "sin_factura", "motivo": "QA G4"}'::jsonb);
  perform pg_temp.yo();  -- los pagos se crean directo, sin las validaciones de pagos_registrar (G5)
  perform _pago_crear('2026-12-03', v_prov, 'Transferencia', v_banco, 20000, null, 'app', null, v_g, 20000);
  perform _pago_crear('2026-11-30', v_prov, 'Transferencia', v_banco, 5000, null, 'app', null, v_g, 5000);
  -- Un pago con cheque de antes de G6 (sin cheques cargados): desde G6 solo pagos_registrar crea pagos con cheque.
  perform set_config('app.pago_cheques', 'on', true);
  perform _pago_crear('2026-12-04', v_prov, 'Cheque', v_banco, 7000, null, 'app', null, v_g, 7000);
  perform set_config('app.pago_cheques', '', true);
  perform _pago_crear('2026-12-04', v_prov, 'Cta. Cte.', v_banco, 8000, null, 'app', null, v_g, 8000);
  v_aj := _pago_crear('2026-12-04', v_prov, 'Transferencia', v_banco, 9000, null, 'app', null, v_g, 9000);
  update pagos set anulado_en = now(), anulado_motivo = 'QA G4' where id = v_aj;
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

  s := cuentas_saldo(v_banco, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('07 100.000 inicial + 30.000 que entra − 20.000 pagado = 110.000 (lo anterior al 01/12, cheque, cta. cte. y anulado no cuentan)', s = 110000, s::text);
  s := cuentas_saldo(v_banco, '2026-12-02');
  insert into _r (caso, ok, detalle) values ('08 saldo a una fecha: al 02/12 = 130.000', s = 130000, s::text);
  s := cuentas_saldo(v_caja_l, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('09 la cuenta de origen baja: 50.000 − 30.000 = 20.000', s = 20000, s::text);

  -- Detalle con acumulado: la última línea es el saldo.
  select count(*), (array_agg(acumulado order by orden desc))[1] into n, s from cuentas_movimientos(v_banco, null, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('10 detalle: saldo inicial + 2 líneas y el acumulado final es el saldo', n = 3 and s = 110000, n || ' líneas, ' || s);

  -- Ajuste: saldo real 105.000 al 10/12.
  v_aj := cuentas_ajustar_saldo(v_banco, '2026-12-10', 105000, 'QA G4 conteo');
  select * into x from ajustes_saldo where id = v_aj;
  insert into _r (caso, ok, detalle) values ('11 ajuste a 105.000: sistema 110.000, diferencia −5.000',
    x.saldo_sistema = 110000 and x.diferencia = -5000 and x.saldo_real = 105000, x.saldo_sistema || ' / ' || x.diferencia);
  s := cuentas_saldo(v_banco, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('12 después del ajuste el saldo es 105.000', s = 105000, s::text);
  select ultimo_ajuste into x from cuentas_resumen() where id = v_banco;
  insert into _r (caso, ok, detalle) values ('13 el resumen trae la fecha del último ajuste', x.ultimo_ajuste = date '2026-12-10', x.ultimo_ajuste::text);

  -- Anular el ajuste vuelve a 110.000; anular el movimiento lo saca: 80.000.
  perform ajustes_anular(v_aj, 'QA G4 ajuste mal cargado');
  s := cuentas_saldo(v_banco, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('14 ajuste anulado: vuelve a 110.000', s = 110000, s::text);
  perform movimientos_anular(v_mov, 'QA G4 depósito repetido');
  s := cuentas_saldo(v_banco, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('15 movimiento anulado: 80.000', s = 80000, s::text);
  insert into _r (caso, ok, detalle) values ('16 la anulación deja historial con motivo',
    exists (select 1 from historial_cambios where tabla = 'movimientos_cuentas' and registro_id = v_mov::text
            and accion = 'anulacion' and motivo = 'QA G4 depósito repetido'), null);
  e := pg_temp.err(format($q$select movimientos_anular(%L, 'otra vez')$q$, v_mov));
  insert into _r (caso, ok, detalle) values ('17 anular dos veces: rechazado', e like 'Ese movimiento ya está anulado%', e);

  -- Rendición de efectivo: la caja del local baja y la de la fábrica sube.
  v_rend := movimientos_registrar('2026-12-05', v_caja_l, v_caja_f, 20000, 'rendicion_efectivo', null);
  insert into _r (caso, ok, detalle) values ('18 rendición: local 50.000 → 30.000 y fábrica 0 → 20.000',
    cuentas_saldo(v_caja_l, '2026-12-31') = 30000 and cuentas_saldo(v_caja_f, '2026-12-31') = 20000,
    cuentas_saldo(v_caja_l, '2026-12-31') || ' / ' || cuentas_saldo(v_caja_f, '2026-12-31'));

  -- Rechazos.
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-05', %L, %L, 1000, 'rendicion_efectivo', null)$q$, v_banco, v_caja_f));
  insert into _r (caso, ok, detalle) values ('19 rendición desde un banco: rechazada', e like 'La rendición de efectivo va de una caja a otra%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-05', %L, %L, 1000, 'transferencia', null)$q$, v_banco, v_banco));
  insert into _r (caso, ok, detalle) values ('20 misma cuenta: rechazado', e like 'Elegí dos cuentas distintas%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-05', %L, %L, 0, 'transferencia', null)$q$, v_banco, v_caja_f));
  insert into _r (caso, ok, detalle) values ('21 importe 0: rechazado', e like 'El importe tiene que ser mayor que cero%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-05', %L, %L, 1000, 'pago_tarjeta', null)$q$, v_banco, v_caja_f));
  -- Desde G8 el pago del resumen existe (escenarios-g8): acá, a una cuenta que no es tarjeta, se rechaza.
  insert into _r (caso, ok, detalle) values ('22 pago de tarjeta a una cuenta que no es tarjeta: rechazado', e like 'El pago del resumen entra a una tarjeta%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-05', %L, %L, 1000, 'transferencia', null)$q$, v_banco, v_sin));
  insert into _r (caso, ok, detalle) values ('23 a una cuenta sin saldo inicial: rechazado', e like 'Cargá el saldo inicial de QA Esc Sin saldo%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-11-20', %L, %L, 1000, 'transferencia', null)$q$, v_banco, v_caja_f));
  insert into _r (caso, ok, detalle) values ('24 fecha anterior al saldo inicial: rechazado', e like 'La fecha es anterior al saldo inicial%', e);
  e := pg_temp.err(format($q$select movimientos_anular(%L, '  ')$q$, v_rend));
  insert into _r (caso, ok, detalle) values ('25 anular sin motivo: rechazado', e like 'Escribí el motivo%', e);
  e := pg_temp.err(format($q$select cuentas_ajustar_saldo(%L, '2026-12-10', 1, '')$q$, v_banco));
  insert into _r (caso, ok, detalle) values ('26 ajuste sin motivo: rechazado', e like 'Escribí el motivo%', e);
  e := pg_temp.err(format($q$select cuentas_ajustar_saldo(%L, '2026-12-10', 1, 'x')$q$, v_sin));
  insert into _r (caso, ok, detalle) values ('27 ajuste sin saldo inicial: rechazado', e like 'Cargá el saldo inicial de QA Esc Sin saldo%', e);
  e := pg_temp.err(format($q$select cuentas_ajustar_saldo(%L, '2026-11-15', 1, 'x')$q$, v_banco));
  insert into _r (caso, ok, detalle) values ('28 ajuste anterior al saldo inicial: rechazado', e like 'La fecha es anterior al saldo inicial%', e);

  -- Renombrar la cuenta no le cambia el saldo (desde G5 los pagos la nombran por id).
  perform cuentas_guardar(v_banco, '{"nombre": "QA Esc Banco renombrado"}'::jsonb);
  s := cuentas_saldo(v_banco, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('29 renombrar la cuenta mantiene sus pagos', s = 80000, s::text);
  select count(*) into n from historial_cambios where tabla = 'pagos' and registro_id in (select pago_id::text from gastos_pagos where gasto_id = v_g) and accion = 'edicion';
  insert into _r (caso, ok, detalle) values ('30 renombrar no llena el historial de pagos', n = 0, n::text);

  -- El saldo inicial es lo que había al empezar ese día: lo del mismo día suma.
  perform movimientos_registrar('2026-12-01', v_caja_l, v_caja_f, 1000, 'rendicion_efectivo', null);
  insert into _r (caso, ok, detalle) values ('36 lo del mismo día del saldo inicial suma',
    cuentas_saldo(v_caja_f, '2026-12-01') = 1000, cuentas_saldo(v_caja_f, '2026-12-01')::text);

  -- Pagos cuya forma no coincide con el tipo de la cuenta (Fudo pone la caja del local
  -- también a débito y transferencia): no mueven nada y se listan «sin cuenta».
  perform pg_temp.yo();
  perform _pago_crear('2026-12-06', v_prov, 'Tarj. Débito', v_caja_l, 4000, null, 'fudo', 'QA-1', v_g, 4000);
  perform _pago_crear('2026-12-06', v_prov, 'Fudo', v_caja_l, 3000, null, 'fudo', 'QA-2', v_g, 3000);
  perform _pago_crear('2026-12-06', v_prov, 'Efectivo', v_caja_l, 2000, null, 'fudo', 'QA-3', v_g, 2000);
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  s := cuentas_saldo(v_caja_l, '2026-12-31');
  insert into _r (caso, ok, detalle) values ('40 débito y forma desconocida en una caja no la mueven; el efectivo sí (29.000 − 2.000)', s = 27000, s::text);
  select count(*) into n from cuentas_pagos_sin_cuenta() where cuenta = 'QA Esc Caja local';
  insert into _r (caso, ok, detalle) values ('41 los dos quedan en «sin cuenta»', n = 2, n::text);
  select count(*) into n from cuentas_pagos_sin_cuenta() where cuenta like 'QA Esc%' and forma_pago in ('Cheque', 'Cta. Cte.');
  insert into _r (caso, ok, detalle) values ('42 cheque y cta. cte. no son «sin cuenta» (no mueven a propósito)', n = 0, n::text);

  -- Un movimiento anulado se describe igual que cuando estaba vivo.
  select descripcion into x from cuentas_movimientos(v_banco, null, null) where documento_id = v_mov;
  insert into _r (caso, ok, detalle) values ('37 anulado con la misma descripción', x.descripcion like 'Depósito desde QA Esc Caja local%', x.descripcion);
end $$;

-- Sin tesoreria.gestionar ni tesoreria.ver (Local QA).
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$
declare e text; n int;
begin
  e := pg_temp.err($q$select movimientos_registrar('2026-12-05', (select id from cajas where nombre = 'QA Esc Caja local'), (select id from cajas where nombre = 'QA Esc Caja fábrica'), 1000, 'transferencia', null)$q$);
  insert into _r (caso, ok, detalle) values ('31 sin permiso: no registra movimientos', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select cuentas_ajustar_saldo((select id from cajas where nombre = 'QA Esc Caja local'), '2026-12-10', 1, 'x')$q$);
  insert into _r (caso, ok, detalle) values ('32 sin permiso: no ajusta', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select * from cuentas_resumen()$q$);
  insert into _r (caso, ok, detalle) values ('33 sin tesoreria.ver: no ve saldos', e like 'No tenés permiso%', e);
  select count(*) into n from movimientos_cuentas;
  insert into _r (caso, ok, detalle) values ('34 sin tesoreria.ver: no lee movimientos', n = 0, n::text);
  e := pg_temp.err($q$select cuentas_guardar(null, '{"nombre": "QA Esc Intruso", "tipo": "banco"}'::jsonb)$q$);
  insert into _r (caso, ok, detalle) values ('35 sin permiso: no da de alta cuentas', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select _cuenta_con_saldo((select id from cajas where nombre = 'QA Esc Caja local'), '2099-01-01')$q$);
  insert into _r (caso, ok, detalle) values ('38 el ayudante _cuenta_con_saldo no se llama desde afuera', e like 'permission denied%', e);
end $$;

-- Sin sesión (anon).
select set_config('role', 'anon', true);
do $$
declare e text;
begin
  e := pg_temp.err($q$select cuentas_guardar(null, '{"nombre": "QA anon"}'::jsonb)$q$);
  insert into _r (caso, ok, detalle) values ('39 anon no ejecuta las RPC de cuentas', e like 'permission denied%', e);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
