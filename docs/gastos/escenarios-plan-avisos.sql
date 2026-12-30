-- Escenarios de 20261231170000_plan_cuentas_avisos.sql. Va dentro de una transacción que se descarta:
--   psql <base> -X -q -v ON_ERROR_STOP=1 -c begin [-f supabase/migrations/20261231170000_plan_cuentas_avisos.sql] -f docs/gastos/escenarios-plan-avisos.sql -c rollback
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated;
grant usage on sequence _r_n_seq to authenticated;

-- Quien edita (con Tesorería, para los ingresos).
insert into auth.users (id, email) values ('00000000-0000-4000-8000-0000000000e1', 'qa-plan-edita@chipacitos.test'), ('00000000-0000-4000-8000-0000000000e2', 'qa-plan-admin@chipacitos.test');
insert into profiles (id, nombre, rol) values ('00000000-0000-4000-8000-0000000000e1', 'QA plan edita', 'administracion_tesoreria'), ('00000000-0000-4000-8000-0000000000e2', 'QA plan admin', 'admin')
  on conflict (id) do update set nombre = excluded.nombre, rol = excluded.rol, estado = 'activo';
insert into persona_permisos (persona_id, permiso, efecto) values ('00000000-0000-4000-8000-0000000000e1', 'plan_cuentas.editar', 'agregar');

create function pg_temp.soy(p text) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-0000000000' || p, 'role', 'authenticated')::text, true);
$$;
-- Corre algo y anota si dio el error esperado (p_error null = tiene que andar).
create function pg_temp.caso(p_caso text, p_sql text, p_error text default null) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    insert into _r (caso, ok, detalle) values (p_caso, p_error is not null and sqlerrm like '%' || p_error || '%', sqlerrm);
    return;
  end;
  insert into _r (caso, ok, detalle) values (p_caso, p_error is null, case when p_error is not null then 'no dio error' end);
end $$;
create function pg_temp.ver(p_caso text, p_ok boolean, p_detalle text default null) returns void language sql as $$
  insert into _r (caso, ok, detalle) values (p_caso, coalesce(p_ok, false), p_detalle);
$$;
create function pg_temp.ultimo(p_id text) returns bigint language sql as $$
  select max(id) from historial_cambios where tabla in ('plan_cuentas', 'tablero_comportamiento') and registro_id = p_id;
$$;
create function pg_temp.visto(p_codigo text) returns jsonb language sql as $$
  select jsonb_build_object('nombre', nombre, 'incluye', incluye, 'tablero_locales', tablero_locales, 'tablero_fabrica', tablero_fabrica, 'activa', activa) from plan_cuentas where codigo = p_codigo;
$$;
create function pg_temp.se_deshace(p_id text) returns boolean language sql as $$
  select se_deshace from plan_cuentas_cambios(null, 500) where id = pg_temp.ultimo(p_id);
$$;
create temp table _u as select (select sucursal from locales_config order by sucursal limit 1) as local;
select pg_temp.soy('e1');

-- 1. Dos pestañas: las dos ven la cuenta como está ahora
select plan_cuenta_guardar(null, format('{"padre":"5.3.01","nombre":"QA %s","tablero_locales":"Servicios","tablero_fabrica":"Servicios y alquiler"}', x)::jsonb) from unnest(array['dos', 'mueve', 'borra', 'usada', 'enciende']) x;
create temp table _c as select nombre, codigo, pg_temp.visto(codigo) as visto from plan_cuentas where nombre in ('QA dos', 'QA mueve', 'QA borra', 'QA usada', 'QA enciende');
create function pg_temp.c(p text) returns text language sql as $$ select codigo from _c where nombre = 'QA ' || p $$;
create function pg_temp.v(p text) returns jsonb language sql as $$ select visto from _c where nombre = 'QA ' || p $$;
select pg_temp.caso('Guarda la primera pestaña', $q$select plan_cuenta_guardar(pg_temp.c('dos'), '{"nombre":"QA primera"}', pg_temp.v('dos'))$q$);
select pg_temp.caso('Guardar desde la vieja se rechaza', $q$select plan_cuenta_guardar(pg_temp.c('dos'), '{"nombre":"QA segunda"}', pg_temp.v('dos'))$q$, 'Alguien cambió «QA primera» mientras la tenías abierta');
select pg_temp.caso('… también si cambia otro dato', $q$select plan_cuenta_guardar(pg_temp.c('dos'), '{"incluye":"QA"}', pg_temp.v('dos'))$q$, 'Alguien cambió');
select pg_temp.caso('Apagar desde la vieja se rechaza', $q$select plan_cuenta_apagar(pg_temp.c('dos'), null, pg_temp.v('dos'))$q$, 'Alguien cambió');
select pg_temp.caso('Mover desde la vieja se rechaza', $q$select plan_cuenta_mover(pg_temp.c('dos'), '5.4.01', pg_temp.v('dos'))$q$, 'Alguien cambió');
select pg_temp.caso('Borrar desde la vieja se rechaza', $q$select plan_cuenta_borrar(pg_temp.c('dos'), pg_temp.v('dos'))$q$, 'Alguien cambió');
select pg_temp.ver('Quedó lo de la primera', (select nombre = 'QA primera' and incluye is null and activa from plan_cuentas where codigo = pg_temp.c('dos')));
select pg_temp.caso('Al volver a abrirla, guarda', $q$select plan_cuenta_guardar(pg_temp.c('dos'), '{"nombre":"QA dos"}', pg_temp.visto(pg_temp.c('dos')))$q$);
select pg_temp.caso('Apaga con lo que se veía', $q$select plan_cuenta_apagar(pg_temp.c('enciende'), null, pg_temp.v('enciende'))$q$);
select pg_temp.caso('Guardar una que otro apagó se rechaza', $q$select plan_cuenta_guardar(pg_temp.c('enciende'), '{"nombre":"QA x"}', pg_temp.v('enciende'))$q$, 'Alguien cambió');
create temp table _ap as select pg_temp.visto(pg_temp.c('enciende')) as visto;
select pg_temp.caso('Enciende con lo que se veía', $q$select plan_cuenta_encender(pg_temp.c('enciende'), (select visto from _ap))$q$);
select pg_temp.caso('Encender desde la vieja se rechaza', $q$select plan_cuenta_encender(pg_temp.c('enciende'), (select visto from _ap))$q$, 'Alguien cambió');
select pg_temp.caso('Mueve con lo que se veía', $q$select plan_cuenta_mover(pg_temp.c('mueve'), '5.4.01', pg_temp.v('mueve'))$q$);
select pg_temp.caso('Una que otro movió ya no está', $q$select plan_cuenta_guardar(pg_temp.c('mueve'), '{"nombre":"QA x"}', pg_temp.v('mueve'))$q$, 'ya no existe');
select pg_temp.caso('Borra con lo que se veía', $q$select plan_cuenta_borrar(pg_temp.c('borra'), pg_temp.v('borra'))$q$);
select pg_temp.caso('Una categoría también', $q$select plan_cuenta_guardar('5.3.01', '{"nombre":"QA cat"}', '{"nombre":"Otro nombre"}')$q$, 'Alguien cambió');
select pg_temp.caso('Sin lo que se veía, como antes', $q$select plan_cuenta_guardar(pg_temp.c('dos'), '{"incluye":"QA algo"}')$q$);
select pg_temp.caso('Cambia una línea con lo que se veía', $q$select tablero_comportamiento_guardar('locales', 'Alquiler', 'variable', 'fijo')$q$);
select pg_temp.caso('La línea desde la vieja se rechaza', $q$select tablero_comportamiento_guardar('locales', 'Alquiler', 'fuera', 'fijo')$q$, 'ahora es gasto variable');
select pg_temp.ver('La línea quedó como la primera', (select comportamiento = 'variable' from tablero_comportamiento where tablero = 'locales' and agrupacion = 'Alquiler'));

-- 2. «Deshacer» solo si se puede
select pg_temp.ver('Se ofrece en un alta sin usar', pg_temp.se_deshace((select codigo from plan_cuentas where nombre = 'QA usada')));
insert into proveedores (nombre, cuenta) values ('QA proveedor avisos', pg_temp.c('usada'));
select pg_temp.ver('No en el alta de una usada', not pg_temp.se_deshace(pg_temp.c('usada')));
select pg_temp.caso('… y la base la rechaza', $q$select plan_cuentas_deshacer(pg_temp.ultimo(pg_temp.c('usada')))$q$, 'ya se usó');
select pg_temp.ver('Se ofrece en un encendido sin usos', pg_temp.se_deshace(pg_temp.c('enciende')));
insert into proveedores (nombre, cuenta) values ('QA proveedor avisos 2', pg_temp.c('enciende'));
select pg_temp.ver('No en el encendido de una con proveedores', not pg_temp.se_deshace(pg_temp.c('enciende')));
select pg_temp.caso('… y la base lo rechaza', $q$select plan_cuentas_deshacer(pg_temp.ultimo(pg_temp.c('enciende')))$q$, 'Elegí a qué cuenta pasan');
select pg_temp.caso('Apaga la que usa un proveedor', $q$select plan_cuenta_apagar(pg_temp.c('usada'), '5.3.01.01')$q$);
select pg_temp.ver('Se ofrece en un apagado', pg_temp.se_deshace(pg_temp.c('usada')));
select pg_temp.ver('Se ofrece en un borrado', pg_temp.se_deshace(pg_temp.c('borra')));
select plan_cuenta_guardar(null, '{"padre":"5.3.01","nombre":"QA borra","tablero_locales":"Servicios","tablero_fabrica":"Servicios y alquiler"}');
select pg_temp.ver('No si el nombre ya se volvió a usar', not pg_temp.se_deshace(pg_temp.c('borra')));
select pg_temp.ver('Se ofrece en una mudanza', pg_temp.se_deshace((select codigo from plan_cuentas where nombre = 'QA mueve')));
insert into proveedores (nombre, cuenta) select 'QA proveedor avisos 3', codigo from plan_cuentas where nombre = 'QA mueve';
select pg_temp.ver('No en la mudanza de una usada', not pg_temp.se_deshace((select codigo from plan_cuentas where nombre = 'QA mueve')));
select plan_cuenta_guardar(null, '{"padre":"5.3","nombre":"QA categoría"}');
select pg_temp.ver('Se ofrece en una categoría vacía', pg_temp.se_deshace((select codigo from plan_cuentas where nombre = 'QA categoría')));
select plan_cuenta_guardar(null, jsonb_build_object('padre', (select codigo from plan_cuentas where nombre = 'QA categoría'), 'nombre', 'QA adentro', 'tablero_locales', 'Servicios', 'tablero_fabrica', 'Servicios y alquiler'));
select pg_temp.ver('No en una categoría con cuentas', not pg_temp.se_deshace((select codigo from plan_cuentas where nombre = 'QA categoría')));
select pg_temp.ver('Se ofrece en un cambio de texto y en una línea', pg_temp.se_deshace(pg_temp.c('dos')) and pg_temp.se_deshace('locales|Alquiler'));
-- Todo lo que se ofrece anda, y todo lo que no (siendo el último) la base lo rechaza.
do $$
declare r record; v_anda boolean;
begin
  for r in select * from plan_cuentas_cambios(null, 500) where nombre like 'QA%' or registro = 'locales|Alquiler' loop
    continue when not _plan_cambio_es_ultimo(r.id, r.tabla, r.registro);
    begin
      perform plan_cuentas_deshacer(r.id);
      raise exception using errcode = 'QA001';
    exception when sqlstate 'QA001' then v_anda := true; when others then v_anda := false;
    end;
    insert into _r (caso, ok, detalle) values ('Lo que se ofrece es lo que anda: ' || r.registro || ' ' || r.accion, v_anda = r.se_deshace, 'anda: ' || v_anda);
  end loop;
end $$;

-- 3. El aviso nombra la cuenta y dice que está apagada
select pg_temp.caso('Gasto con una apagada', $q$insert into gastos (fecha, local, cuenta, monto, forma_pago, estado, origen) select '2026-12-05', local, pg_temp.c('usada'), 1, 'Efectivo', 'Pendiente de pago', 'manual' from _u$q$, '«QA usada» está apagada en el plan de cuentas. Elegí otra.');
select pg_temp.caso('Regla de Fudo con una apagada', $q$select gastos_fudo_equivalencia_guardar('QA fudo avisos', pg_temp.c('usada'))$q$, '«QA usada» está apagada');
select pg_temp.caso('Proveedor nuevo con una apagada', $q$select proveedores_alta_rapida('QA proveedor avisos 4', '20-12345678-6', pg_temp.c('usada'))$q$, '«QA usada» está apagada');
select pg_temp.caso('Gasto que se repite con una apagada', $q$select gastos_recurrente_guardar(null, 'QA se repite', (select local from _u), pg_temp.c('usada'), (select id from proveedores where nombre = 'QA proveedor avisos'), 10, false, 'Efectivo', 10, false, '2026-12-01', null, null)$q$, '«QA usada» está apagada');
select pg_temp.caso('Gasto con una que no es de Gastos', $q$insert into gastos (fecha, local, cuenta, monto, forma_pago, estado, origen) select '2026-12-05', local, '2.2.01.01', 1, 'Efectivo', 'Pendiente de pago', 'manual' from _u$q$, '«Sueldos a pagar» no se usa en Gastos');
select pg_temp.caso('Gasto con una que no existe', $q$insert into gastos (fecha, local, cuenta, monto, forma_pago, estado, origen) select '2026-12-05', local, '9.9', 1, 'Efectivo', 'Pendiente de pago', 'manual' from _u$q$, 'La cuenta 9.9 no se usa');

-- 4. Un préstamo en una categoría nueva
select plan_cuenta_guardar(null, '{"padre":"2.4","nombre":"QA otros préstamos"}');
select plan_cuenta_guardar(null, jsonb_build_object('padre', (select codigo from plan_cuentas where nombre = 'QA otros préstamos'), 'nombre', 'QA financiera', 'tablero_locales', 'No va al resultado', 'tablero_fabrica', 'No va al resultado'));
insert into cajas (nombre, tipo, saldo_inicial, saldo_inicial_fecha) values ('QA caja avisos', 'banco', 0, _hoy_ar());
create function pg_temp.ingreso(p text) returns uuid language sql as $$ select ingresos_registrar(_hoy_ar(), (select id from cajas where nombre = 'QA caja avisos'), 10, p, null) $$;
select pg_temp.caso('Ingreso a un préstamo de una categoría nueva', $q$select pg_temp.ingreso((select codigo from plan_cuentas where nombre = 'QA financiera'))$q$);
select pg_temp.caso('Ingreso a los de siempre', $q$select pg_temp.ingreso(x) from unnest(array['3.2.01.01', '2.4.01.01', '2.4.01.02']) x$q$);
select pg_temp.caso('No a Sueldos a pagar', $q$select pg_temp.ingreso('2.2.01.01')$q$, 'Un ingreso es un aporte o un préstamo');
select pg_temp.caso('No a Retiros del socio', $q$select pg_temp.ingreso('3.1.01.01')$q$, 'Un ingreso es un aporte o un préstamo');
select pg_temp.caso('No a la categoría', $q$select pg_temp.ingreso('2.4.01')$q$, 'Un ingreso es un aporte o un préstamo');

select case when ok then 'OK' else 'FALLA' end as r, n, caso, detalle from _r where not ok
union all select 'TOTAL', count(*)::int, count(*) filter (where ok) || ' bien', count(*) filter (where not ok) || ' mal' from _r;
