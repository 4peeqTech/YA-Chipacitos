-- Escenarios de Gastos y pagos G9: mes cerrado.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g9.sql
--
-- Antes de aplicar las migraciones: "begin;" + 20261210200000_gastos_mes_cerrado.sql + 20261210210000_gastos_mes_cerrado_qa.sql
-- + este archivo sin su "begin;".
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
-- Arma documentos de octubre con el mes abierto, cierra octubre y prueba que no se pueda tocar nada de ese mes.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
create temp table _ids (k text primary key, id uuid);
grant all on _r, _ids to authenticated, service_role, anon;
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

create function pg_temp.id(p text) returns uuid language sql as $$ select id from _ids where k = p $$;
create function pg_temp.estado(p uuid) returns text language sql as $$ select estado from gastos where id = p $$;
create function pg_temp.cerrado(e text) returns boolean language sql as $$ select coalesce(e like 'El mes 2026-10 está cerrado%', false) $$;

create function pg_temp.gasto(p_prov uuid, p_monto numeric, p_fecha date, p_periodo text default null) returns uuid language sql as $$
  select gastos_guardar(p_fecha => p_fecha, p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => p_prov,
    p_monto => p_monto, p_forma_pago => 'Transferencia', p_observaciones => 'QA G9',
    p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G9"}'::jsonb, p_periodo => p_periodo);
$$;

create function pg_temp.editar(p_id uuid, p_monto numeric, p_obs text) returns uuid language sql as $$
  select gastos_guardar(p_id => p_id, p_fecha => g.fecha, p_local => g.local, p_cuenta => g.cuenta, p_proveedor_id => g.proveedor_id,
    p_monto => p_monto, p_forma_pago => g.forma_pago, p_observaciones => p_obs,
    p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G9"}'::jsonb, p_periodo => g.periodo)
  from gastos g where g.id = p_id;
$$;

create function pg_temp.pagar(p_gasto uuid, p_fecha date, p_importe numeric) returns uuid language sql as $$
  select pagos_registrar(jsonb_build_object('fecha', p_fecha, 'forma', 'Transferencia', 'cuenta_id', pg_temp.id('banco'), 'importe', p_importe),
                         jsonb_build_array(jsonb_build_object('gasto_id', p_gasto)));
$$;

-- Un ítem de Fudo (YA! VERA) con un pago.
create function pg_temp.fudo(p_id text, p_fecha date, p_monto numeric, p_pago_fecha date default null, p_cancelado boolean default false)
returns jsonb language sql as $$
  select gastos_fudo_aplicar('YA! VERA', jsonb_build_array(jsonb_build_object(
    'fudo_id', p_id, 'fecha', p_fecha, 'monto', p_monto, 'proveedor', 'QA Fudo G9', 'estado', 'PAID', 'cancelado', p_cancelado,
    'pagos', case when p_pago_fecha is null then '[]'::jsonb
                  else jsonb_build_array(jsonb_build_object('id', p_id || '-P', 'fecha', p_pago_fecha, 'monto', p_monto, 'forma', 'Efectivo')) end)),
    false, 'script');
$$;

insert into _r (caso, ok, detalle) values
  ('01 existen periodos, gastos.fudo_espera y los controles en las tablas',
   to_regclass('public.periodos') is not null
     and exists (select 1 from information_schema.columns where table_name = 'gastos' and column_name = 'fudo_espera')
     and (select count(*) from pg_trigger where tgname like '%zz_periodo' or tgname = 'gastos_pagos_zz_espera') = 8,
   (select count(*) from pg_trigger where tgname like '%zz_periodo' or tgname = 'gastos_pagos_zz_espera')::text);

-- Desde 20261210220000 reabrir exige «Reabrir meses» (no viene con Admin): se le da a qa-admin para estos escenarios.
insert into persona_permisos (persona_id, permiso, efecto)
values ('37794588-426a-4699-85df-889b6b828e07', 'gastos.reabrir_mes', 'agregar') on conflict do nothing;

-- Sin permiso.
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$
declare e text;
begin
  e := pg_temp.err($q$select periodos_cerrar('2026-10')$q$);
  insert into _r (caso, ok, detalle) values ('02 sin gastos.cerrar_mes no se cierra', e like 'No tenés permiso%', e);
  e := pg_temp.err($q$select periodos_reabrir('2026-10', 'x')$q$);
  insert into _r (caso, ok, detalle) values ('03 sin «Reabrir meses» no se reabre', e like 'Solo quien tiene «Reabrir meses»%', e);
end $$;

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

-- Octubre abierto: se arman los documentos de octubre.
do $$
declare
  v_banco uuid; v_caja uuid; v_prov uuid; v_cli uuid; g uuid; p uuid; x record; e text;
begin
  v_banco := cuentas_guardar(null, '{"nombre": "QA Esc G9 Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 1000000, "saldo_inicial_fecha": "2026-09-01"}'::jsonb);
  v_caja  := cuentas_guardar(null, '{"nombre": "QA Esc G9 Caja", "tipo": "efectivo", "unidad": "YA! FABRICA", "saldo_inicial": 100000, "saldo_inicial_fecha": "2026-09-01"}'::jsonb);
  v_prov  := proveedores_alta_rapida('QA G9 Prov', '20-99999998-1', '5.1.01.01');
  v_cli   := clientes_alta_rapida('QA G9 Cliente', '30-99999998-7');
  insert into _ids values ('banco', v_banco), ('caja', v_caja), ('prov', v_prov), ('cli', v_cli);

  insert into _ids values ('g_oct', pg_temp.gasto(v_prov, 50000, '2026-10-15'));
  insert into _ids values ('g_oct_pagado', pg_temp.gasto(v_prov, 20000, '2026-10-16'));
  insert into _ids values ('p_oct', pg_temp.pagar(pg_temp.id('g_oct_pagado'), '2026-10-20', 20000));
  insert into _ids values ('g_dic', pg_temp.gasto(v_prov, 30000, '2026-12-02'));
  insert into _ids values ('cobro_oct', cobros_registrar(jsonb_build_object('fecha', '2026-10-10', 'cliente_id', v_cli, 'unidad', 'YA! FABRICA',
    'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 40000, 'concepto', 'QA G9'), '[]'::jsonb));
  insert into _ids values ('mov_oct', movimientos_registrar('2026-10-12', v_caja, v_banco, 10000, 'deposito', 'QA G9'));
  -- Cheque propio entregado en octubre (se debita después).
  g := pg_temp.gasto(v_prov, 15000, '2026-10-18');
  p := pagos_registrar(jsonb_build_object('fecha', '2026-10-18', 'forma', 'Cheque', 'cuenta_id', v_banco,
         'cheques', jsonb_build_array(jsonb_build_object('numero', 'QA-G9-1', 'fecha_cobro', '2026-12-20', 'importe', 15000))),
       jsonb_build_array(jsonb_build_object('gasto_id', g)));
  insert into _ids values ('cheque', (select id from cheques where pago_id = p));
  -- Gasto de Fudo de octubre, ya cargado y pagado antes del cierre.
  perform pg_temp.fudo('QA-G9-F1', '2026-10-05', 8000, '2026-10-05');
  insert into _ids values ('f1', (select id from gastos where local = 'YA! VERA' and fudo_id = 'QA-G9-F1'));

  e := pg_temp.err($q$select periodos_cerrar('2027-01')$q$);
  insert into _r (caso, ok, detalle) values ('04 no se cierra un mes que no empezó', e like 'No se puede cerrar un mes que todavía no empezó%', e);
  e := pg_temp.err($q$select periodos_reabrir('2026-10', 'x')$q$);
  insert into _r (caso, ok, detalle) values ('05 no se reabre un mes abierto', e like 'El mes 2026-10 no está cerrado%', e);
end $$;

-- Un gasto de Fudo de octubre en espera necesita octubre cerrado: se cierra.
do $$
declare j jsonb; x record;
begin
  j := periodos_cerrar('2026-10');
  select * into x from periodos where periodo = '2026-10';
  insert into _r (caso, ok, detalle) values ('06 se cierra octubre: queda quién y cuándo',
    x.estado = 'cerrado' and x.cerrado_por = '37794588-426a-4699-85df-889b6b828e07' and x.cerrado_en is not null, j::text);
  insert into _r (caso, ok, detalle) values ('07 cerrarlo otra vez avisa que ya está cerrado',
    pg_temp.err($q$select periodos_cerrar('2026-10')$q$) like 'El mes 2026-10 ya está cerrado%', null);
end $$;

-- Gastos de octubre.
do $$
declare e text; g uuid; v_prov uuid := pg_temp.id('prov');
begin
  e := pg_temp.err(format($q$select pg_temp.gasto(%L, 1000, '2026-10-10')$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('08 crear un gasto de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select pg_temp.gasto(%L, 1000, '2026-11-02', '2026-10')$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('09 un gasto de noviembre imputado a octubre: rechazado (vale el período)', pg_temp.cerrado(e), e);
  g := pg_temp.gasto(v_prov, 1000, '2026-10-30', '2026-11');
  insert into _r (caso, ok, detalle) values ('10 un gasto con fecha de octubre imputado a noviembre: se carga', g is not null, null);
  e := pg_temp.err(format($q$select pg_temp.editar(%L, 55000, 'QA G9')$q$, pg_temp.id('g_oct')));
  insert into _r (caso, ok, detalle) values ('11 editar el monto de un gasto de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select pg_temp.editar(%L, 50000, 'otra nota')$q$, pg_temp.id('g_oct')));
  insert into _r (caso, ok, detalle) values ('12 editar solo la nota: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select gastos_guardar(p_id => %L, p_fecha => '2026-11-15', p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01',
        p_proveedor_id => %L, p_monto => 50000, p_forma_pago => 'Transferencia', p_observaciones => 'QA G9',
        p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G9"}'::jsonb, p_periodo => '2026-11')$q$, pg_temp.id('g_oct'), v_prov));
  insert into _r (caso, ok, detalle) values ('13 pasarlo a noviembre: rechazado (sacarlo de octubre también es tocarlo)', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select gastos_anular(%L, 'QA G9')$q$, pg_temp.id('g_oct')));
  insert into _r (caso, ok, detalle) values ('14 anular un gasto de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select pg_temp.editar(%L, 31000, 'QA G9')$q$, pg_temp.id('g_dic')));
  insert into _r (caso, ok, detalle) values ('15 un gasto de diciembre se edita igual', e is null, e);
end $$;

-- Pagos.
do $$
declare e text; p uuid;
begin
  e := pg_temp.err(format($q$select pg_temp.pagar(%L, '2026-10-25', 50000)$q$, pg_temp.id('g_oct')));
  insert into _r (caso, ok, detalle) values ('16 pagar un gasto de octubre con fecha de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select pg_temp.pagar(%L, '2026-10-25', 31000)$q$, pg_temp.id('g_dic')));
  insert into _r (caso, ok, detalle) values ('17 un pago con fecha de octubre (de un gasto de diciembre): rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select pagos_anular(%L, 'QA G9')$q$, pg_temp.id('p_oct')));
  insert into _r (caso, ok, detalle) values ('18 anular un pago de octubre: rechazado', pg_temp.cerrado(e), e);
  p := pg_temp.pagar(pg_temp.id('g_oct'), '2026-12-05', 50000);
  insert into _r (caso, ok, detalle) values ('19 pagar en diciembre un gasto de octubre: se puede (el pago es de diciembre)',
    pg_temp.estado(pg_temp.id('g_oct')) = 'Pagado', pg_temp.estado(pg_temp.id('g_oct')));
  perform pagos_anular(p, 'QA G9 pago de diciembre');
  insert into _r (caso, ok, detalle) values ('20 y anular ese pago de diciembre también',
    pg_temp.estado(pg_temp.id('g_oct')) = 'Pendiente de pago', pg_temp.estado(pg_temp.id('g_oct')));
end $$;

-- Cobros, movimientos, ajustes y cheques.
do $$
declare e text;
begin
  e := pg_temp.err(format($q$select cobros_registrar(jsonb_build_object('fecha', '2026-10-11', 'cliente_id', %L, 'unidad', 'YA! FABRICA',
        'forma', 'Transferencia', 'cuenta_id', %L, 'importe', 1000, 'concepto', 'QA G9'), '[]'::jsonb)$q$, pg_temp.id('cli'), pg_temp.id('banco')));
  insert into _r (caso, ok, detalle) values ('21 un cobro con fecha de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select cobros_anular(%L, 'QA G9')$q$, pg_temp.id('cobro_oct')));
  insert into _r (caso, ok, detalle) values ('22 anular un cobro de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-10-20', %L, %L, 1000, 'deposito', 'QA G9')$q$, pg_temp.id('caja'), pg_temp.id('banco')));
  insert into _r (caso, ok, detalle) values ('23 un movimiento con fecha de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select movimientos_anular(%L, 'QA G9')$q$, pg_temp.id('mov_oct')));
  insert into _r (caso, ok, detalle) values ('24 anular un movimiento de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select cuentas_ajustar_saldo(%L, '2026-10-31', 1, 'QA G9')$q$, pg_temp.id('banco')));
  insert into _r (caso, ok, detalle) values ('25 un ajuste de saldo con fecha de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'debitar', '{"fecha": "2026-10-28"}'::jsonb)$q$, pg_temp.id('cheque')));
  insert into _r (caso, ok, detalle) values ('26 debitar un cheque con fecha de octubre: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select cheques_marcar(%L, 'debitar', '{"fecha": "2026-12-09"}'::jsonb)$q$, pg_temp.id('cheque')));
  insert into _r (caso, ok, detalle) values ('27 el cheque de octubre se debita en diciembre', e is null and (select estado from cheques where id = pg_temp.id('cheque')) = 'debitado', e);
  e := pg_temp.err($q$select gastos_generar_recurrentes()$q$);
  insert into _r (caso, ok, detalle) values ('28 generar los que se repiten no falla con octubre cerrado', e is null, e);
end $$;

-- FUDO.
do $$
declare j jsonb; g uuid; x record; n int; tot numeric; e text;
begin
  tot := (gastos_resumen('2026-10-01', '2026-10-31')->>'total_periodo')::numeric;
  j := pg_temp.fudo('QA-G9-F2', '2026-10-20', 7000, '2026-10-20');
  g := (select id from gastos where local = 'YA! VERA' and fudo_id = 'QA-G9-F2');
  insert into _ids values ('f2', g);
  select * into x from gastos where id = g;
  insert into _r (caso, ok, detalle) values ('29 un gasto de Fudo de octubre entra en espera, con lo que mandó Fudo',
    x.en_espera and x.fudo_espera->>'fudo_id' = 'QA-G9-F2' and (j->>'en_espera')::int = 1, j::text);
  select count(*) into n from gastos_pagos where gasto_id = g;
  insert into _r (caso, ok, detalle) values ('30 su pago de octubre espera con él (no se crea)', n = 0, n::text);
  insert into _r (caso, ok, detalle) values ('31 no suma: ni en v_gastos, ni en el total de octubre, ni en la agenda',
    not exists (select 1 from v_gastos where id = g)
      and (gastos_resumen('2026-10-01', '2026-10-31')->>'total_periodo')::numeric = tot
      and not exists (select 1 from gastos_agenda() where gasto_id = g), tot::text);
  insert into _r (caso, ok, detalle) values ('32 aparece en el filtro «En espera» (sin importar las fechas)',
    exists (select 1 from gastos_listar(p_desde => '2026-12-01', p_hasta => '2026-12-31', p_estado => 'espera') where id = g)
      and (gastos_resumen()->>'espera_count')::int >= 1, null);
  e := pg_temp.err(format($q$select pg_temp.pagar(%L, '2026-12-05', 7000)$q$, g));
  insert into _r (caso, ok, detalle) values ('33 un gasto en espera no se paga', e like 'Este gasto de Fudo está en espera%', e);
  -- Sincronizar otra vez no lo duplica y sigue en espera.
  perform pg_temp.fudo('QA-G9-F2', '2026-10-20', 7500, '2026-10-20');
  select * into x from gastos where id = g;
  insert into _r (caso, ok, detalle) values ('34 si Fudo lo cambia sigue en espera, con el monto nuevo',
    x.en_espera and x.monto = 7500 and (select count(*) from gastos where local = 'YA! VERA' and fudo_id = 'QA-G9-F2') = 1, x.monto::text);

  -- Cambio de Fudo a un gasto de octubre que ya contaba.
  j := pg_temp.fudo('QA-G9-F1', '2026-10-05', 9000, '2026-10-05');
  select * into x from gastos where id = pg_temp.id('f1');
  insert into _r (caso, ok, detalle) values ('35 un cambio de Fudo a un gasto de octubre no se aplica: queda pendiente',
    x.monto = 8000 and not x.en_espera and (x.fudo_espera->>'monto')::numeric = 9000, j::text);
  insert into _r (caso, ok, detalle) values ('36 y aparece en el filtro «En espera»',
    exists (select 1 from gastos_listar(p_estado => 'espera') where id = pg_temp.id('f1')), null);
  j := pg_temp.fudo('QA-G9-F1', '2026-10-05', 8000, '2026-10-05', true);
  insert into _r (caso, ok, detalle) values ('37 si Fudo lo cancela tampoco se anula',
    pg_temp.estado(pg_temp.id('f1')) = 'Pagado' and (select fudo_espera from gastos where id = pg_temp.id('f1')) is not null, pg_temp.estado(pg_temp.id('f1')));
  perform pg_temp.fudo('QA-G9-F1', '2026-10-05', 8000, '2026-10-05');
  insert into _r (caso, ok, detalle) values ('38 si Fudo vuelve a lo de antes, deja de estar pendiente',
    (select fudo_espera from gastos where id = pg_temp.id('f1')) is null, null);

  -- Un gasto de Fudo de diciembre con el pago de octubre: el pago espera.
  perform pg_temp.fudo('QA-G9-F3', '2026-12-03', 6000, '2026-10-30');
  select * into x from gastos where local = 'YA! VERA' and fudo_id = 'QA-G9-F3';
  insert into _r (caso, ok, detalle) values ('39 un pago de Fudo con fecha de octubre (gasto de diciembre) se registra el 01/12',
    not x.en_espera and x.estado = 'Pagado' and x.fudo_espera is null
      and (select p.fecha from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = x.id) = date '2026-12-01', x.estado);
end $$;

-- Ceci elige el mes.
do $$
declare e text; j jsonb; x record; g uuid := pg_temp.id('f2');
begin
  e := pg_temp.err(format($q$select gastos_espera_resolver(%L, '2026-10')$q$, g));
  insert into _r (caso, ok, detalle) values ('40 mandarlo a octubre cerrado: rechazado', pg_temp.cerrado(e), e);
  e := pg_temp.err(format($q$select gastos_espera_resolver(%L, '')$q$, g));
  insert into _r (caso, ok, detalle) values ('41 sin mes: rechazado', e like 'Elegí el mes%', e);
  j := gastos_espera_resolver(g, '2026-11');
  select * into x from gastos where id = g;
  insert into _r (caso, ok, detalle) values ('42 a noviembre: sale de espera con fecha 01/11 y la de Fudo en la nota',
    not x.en_espera and x.periodo = '2026-11' and x.fecha = date '2026-11-01' and x.observaciones like '%20/10/2026%' and x.fudo_espera is null, j::text);
  insert into _r (caso, ok, detalle) values ('43 su pago se crea el 01/11 y el gasto queda pagado',
    x.estado = 'Pagado' and (select p.fecha from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = g) = date '2026-11-01', x.estado);
  perform pg_temp.fudo('QA-G9-F2', '2026-10-20', 7500, '2026-10-20');
  select * into x from gastos where id = g;
  insert into _r (caso, ok, detalle) values ('44 la siguiente sincronización no lo devuelve a octubre ni duplica el pago',
    x.fecha = date '2026-11-01' and x.fudo_espera is null and (select count(*) from gastos_pagos where gasto_id = g) = 1, x.fecha::text);
  e := pg_temp.err(format($q$select gastos_espera_resolver(%L, '2026-11')$q$, g));
  insert into _r (caso, ok, detalle) values ('45 resolver otra vez: ya no está en espera', e like 'Este gasto ya no está en espera%', e);
end $$;

-- Cerrar con gastos en espera avisa; los cobros de Fudo se guardan igual y marcan la importación.
do $$
declare j jsonb;
begin
  perform pg_temp.fudo('QA-G9-F4', '2026-10-22', 3000);
  perform periodos_reabrir('2026-10', 'QA G9 para probar el aviso');
  j := periodos_cerrar('2026-10');
  insert into _r (caso, ok, detalle) values ('46 cerrar con un gasto en espera de ese mes devuelve cuántos hay (y cierra igual)',
    (j->>'en_espera')::int >= 1 and _periodo_cerrado('2026-10'), j::text);
  insert into _r (caso, ok, detalle) values ('47 la lista de meses muestra octubre cerrado, por quién y lo que queda en espera',
    exists (select 1 from periodos_listar() l where l.periodo = '2026-10' and l.estado = 'cerrado' and l.cerrado_por_nombre is not null and l.en_espera >= 1), null);
end $$;

reset role;
do $$
declare j jsonb;
begin
  j := fudo_cobros_aplicar('YA! VERA', '2026-10-25', '2026-11-02',
    '[{"fecha": "2026-10-31", "caja_fudo": "", "medio": "QA G9 medio", "importe": 1234}, {"fecha": "2026-11-01", "caja_fudo": "", "medio": "QA G9 medio", "importe": 10}]'::jsonb, 'script');
  insert into _r (caso, ok, detalle) values ('48 cobros de Fudo de octubre: se guardan y la importación queda marcada',
    j->'meses_cerrados' = '["2026-10"]'::jsonb and exists (select 1 from fudo_cobros_dia where local = 'YA! VERA' and medio = 'QA G9 medio' and fecha = '2026-10-31'), j::text);
  j := fudo_cobros_aplicar('YA! VERA', '2026-10-25', '2026-11-02',
    '[{"fecha": "2026-10-31", "caja_fudo": "", "medio": "QA G9 medio", "importe": 1234}, {"fecha": "2026-11-01", "caja_fudo": "", "medio": "QA G9 medio", "importe": 20}]'::jsonb, 'script');
  insert into _r (caso, ok, detalle) values ('49 si lo de octubre no cambió, no marca nada', j->'meses_cerrados' = 'null'::jsonb, j::text);
end $$;
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

-- Reabrir.
do $$
declare e text; n int;
begin
  e := pg_temp.err($q$select periodos_reabrir('2026-10', '  ')$q$);
  insert into _r (caso, ok, detalle) values ('50 reabrir sin motivo: rechazado', e like 'Contá por qué se reabre%', e);
  perform periodos_reabrir('2026-10', 'QA G9: faltaba una factura');
  select count(*) into n from historial_cambios where tabla = 'periodos' and registro_id = '2026-10' and motivo = 'QA G9: faltaba una factura';
  insert into _r (caso, ok, detalle) values ('51 reabrir con motivo deja historial', n = 1 and not _periodo_cerrado('2026-10'), n::text);
  e := pg_temp.err(format($q$select pg_temp.editar(%L, 55000, 'QA G9 reabierto')$q$, pg_temp.id('g_oct')));
  insert into _r (caso, ok, detalle) values ('52 con octubre reabierto el gasto se edita', e is null and (select monto from gastos where id = pg_temp.id('g_oct')) = 55000, e);
  e := pg_temp.err(format($q$select pagos_anular(%L, 'QA G9')$q$, pg_temp.id('p_oct')));
  insert into _r (caso, ok, detalle) values ('53 y el pago de octubre se anula', e is null, e);
  perform pg_temp.fudo('QA-G9-F3', '2026-12-03', 6000, '2026-10-30');
  insert into _r (caso, ok, detalle) values ('54 con octubre reabierto, el pago de Fudo vuelve a su fecha (30/10) en la siguiente sincronización',
    (select p.fecha from gastos g join gastos_pagos a on a.gasto_id = g.id join pagos p on p.id = a.pago_id
      where g.local = 'YA! VERA' and g.fudo_id = 'QA-G9-F3' and p.anulado_en is null) = date '2026-10-30', null);
end $$;

-- Ajustes del code review (20261210210000).
do $$
declare e text; j jsonb; x record; g uuid;
begin
  -- Un gasto en espera de noviembre no va a octubre (antes que su fecha).
  perform pg_temp.fudo('QA-G9-F7', '2026-12-03', 4000, '2026-11-28');
  perform periodos_cerrar('2026-11');
  perform pg_temp.fudo('QA-G9-F5', '2026-11-10', 2000, '2026-11-10');
  g := (select id from gastos where local = 'YA! VERA' and fudo_id = 'QA-G9-F5');
  e := pg_temp.err(format($q$select gastos_espera_resolver(%L, '2026-10')$q$, g));
  insert into _r (caso, ok, detalle) values ('55 un gasto en espera no va a un mes anterior al suyo', e like 'Un gasto en espera va a su mes (2026-11)%', e);
  j := gastos_espera_resolver(g, '2026-12');
  insert into _r (caso, ok, detalle) values ('56 a diciembre: su pago de noviembre se registra el 01/12',
    pg_temp.estado(g) = 'Pagado' and (select p.fecha from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = g) = date '2026-12-01', j::text);

  -- Un pago de Fudo que estaba en noviembre (ahora cerrado) y Fudo lo pasa a diciembre: queda pendiente.
  perform pg_temp.fudo('QA-G9-F7', '2026-12-03', 4000, '2026-12-02');
  select g2.fudo_espera, (select p.fecha from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = g2.id and p.anulado_en is null) f
    into x from gastos g2 where local = 'YA! VERA' and fudo_id = 'QA-G9-F7';
  insert into _r (caso, ok, detalle) values ('57 mover un pago de Fudo desde un mes cerrado: no se mueve y queda pendiente',
    x.fudo_espera is not null and x.f = date '2026-11-28', x.f::text);
  perform periodos_reabrir('2026-11', 'QA G9 fin');

  -- Un gasto de Fudo con período cargado a mano sigue la fecha de Fudo.
  perform pg_temp.fudo('QA-G9-F6', '2026-12-05', 1000);
  update gastos set periodo = '2026-11' where local = 'YA! VERA' and fudo_id = 'QA-G9-F6';
  perform pg_temp.fudo('QA-G9-F6', '2026-12-06', 1000);
  j := pg_temp.fudo('QA-G9-F6', '2026-12-06', 1000);
  insert into _r (caso, ok, detalle) values ('58 con período a mano, la fecha de Fudo se aplica y no queda «cambiado» para siempre',
    (select fecha from gastos where local = 'YA! VERA' and fudo_id = 'QA-G9-F6') = date '2026-12-06' and (j->>'cambiados')::int = 0, j::text);

  insert into _r (caso, ok, detalle) values ('59 el resumen separa los en espera de los cambios pendientes',
    gastos_resumen() ? 'cambios_espera_count'
      and (gastos_resumen()->>'espera_count')::int = (select count(*) from gastos where en_espera and estado <> 'Anulado'), gastos_resumen()::text);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
