-- Escenarios de 20261216110000_rol_administracion_tesoreria (begin … rollback; no cambia nada).
-- Correr DESPUÉS de la migración (o pegarla antes, dentro de la misma transacción).
begin;
create temp table _r (caso text, ok boolean, detalle text);
grant all on _r to authenticated;
create temp table _p as
select (select id from profiles where nombre = 'Cecilia Cabrera') ceci,
       (select pr.id from profiles pr join auth.users u on u.id = pr.id where u.email = 'qa-gerencia-directiva@chipacitos.test') directiva,
       (select pr.id from profiles pr join auth.users u on u.id = pr.id where u.email = 'qa-local@chipacitos.test') local_,
       (select id from profiles where rol = 'admin' and estado = 'activo' and nombre <> 'Cecilia Cabrera' limit 1) admin_;
grant all on _p to authenticated;

create or replace function pg_temp.como(p uuid) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
$$;

-- Ceci
select pg_temp.como((select ceci from _p));
set local role authenticated;
insert into _r select 'Ceci: ya no es Admin', not es_admin(), (select rol from profiles where id = (select ceci from _p));
insert into _r select 'Ceci: ve Gastos (tabla)', (select count(*) from gastos) > 0, (select count(*) from gastos)::text;
insert into _r select 'Ceci: ve la lista (v_gastos_todos)', (select count(*) from v_gastos_todos) > 0, null;
insert into _r select 'Ceci: ve pagos de gastos', (select count(*) from v_gastos_pagos) >= 0 and _gastos_ver(), null;
insert into _r select 'Ceci: ve gastos que se repiten', (select count(*) from v_gastos_recurrentes) = (select count(*) from gastos_recurrentes), null;
insert into _r select 'Ceci: carga, clasifica, configura', _gastos_cargar() and _gastos_clasificar() and _gastos_config(), null;
insert into _r select 'Ceci: unidades y proveedores', _unidades_gestionar() and _proveedores_gestionar(), null;
insert into _r select 'Ceci: ve unidades (locales_config)', (select count(*) from locales_config) > 1, (select count(*) from locales_config)::text;
insert into _r select 'Ceci: ve formas de pago y proveedores', (select count(*) from formas_pago) > 0 and (select count(*) from proveedores) > 0, null;
insert into _r select 'Ceci: Tesorería y cuenta corriente', _tesoreria_ver() and _tesoreria_gestionar() and tiene_permiso('clientes.ver_cc'), null;
insert into _r select 'Ceci: facturas de Compras', tiene_permiso('compras.ver_plata') and tiene_permiso('compras.facturas'), null;
insert into _r select 'Ceci: cerrar meses (ajuste propio)', tiene_permiso('gastos.cerrar_mes'), null;
insert into _r select 'Ceci: NO reabre meses ni gestiona usuarios', not tiene_permiso('gastos.reabrir_mes') and not tiene_permiso('usuarios.gestionar'), null;
insert into _r select 'Ceci: NO tiene Fábrica ni Conexión Fudo', not tiene_permiso('pantalla:fabrica-conteos') and not tiene_permiso('pantalla:integraciones_fudo'), null;
insert into _r select 'Ceci: la agenda le responde', (select count(*) from gastos_agenda()) > 0, null;
reset role;

-- Gerencia Directiva QA: tiene la pantalla Gastos, no carga
select pg_temp.como((select directiva from _p));
set local role authenticated;
insert into _r select 'Directiva: ve Gastos', (select count(*) from gastos) > 0, null;
insert into _r select 'Directiva: NO carga ni clasifica', not _gastos_cargar() and not _gastos_clasificar(), null;
reset role;

-- Local QA: nada de plata
select pg_temp.como((select local_ from _p));
set local role authenticated;
insert into _r select 'Local: no ve gastos', (select count(*) from gastos) = 0 and (select count(*) from v_gastos_todos) = 0, null;
insert into _r select 'Local: no ve pagos ni recurrentes', (select count(*) from gastos_pagos) = 0 and (select count(*) from v_gastos_recurrentes) = 0, null;
insert into _r select 'Local: no ve facturas de Compras', (select count(*) from v_compras_facturas) = 0, null;
insert into _r select 'Local: no carga', not _gastos_cargar() and not _proveedores_gestionar() and not _unidades_gestionar(), null;
reset role;

-- Admin sigue entrando a todo
select pg_temp.como((select admin_ from _p));
set local role authenticated;
insert into _r select 'Admin: todo igual', _gastos_ver() and _gastos_cargar() and _gastos_config() and _gastos_clasificar() and _proveedores_gestionar() and (select count(*) from v_compras_facturas) > 0, null;
reset role;

select caso, ok, detalle from _r;
rollback;
