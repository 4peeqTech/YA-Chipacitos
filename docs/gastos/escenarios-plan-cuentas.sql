-- Escenarios de 20261231150000_plan_cuentas_editar.sql. Va dentro de una transacción que se descarta:
--   psql <base> -X -q -v ON_ERROR_STOP=1 -c begin [-f supabase/migrations/20261231150000_plan_cuentas_editar.sql] -f docs/gastos/escenarios-plan-cuentas.sql -c rollback
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated;
grant usage on sequence _r_n_seq to authenticated;

-- Quien edita (sin ser Admin) y un Admin sin el permiso.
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

create temp table _antes as select codigo, nombre, rubro_gasto, categoria_gasto, tablero_locales, tablero_fabrica, uso_gastos from plan_cuentas;
create temp table _u as select (select sucursal from locales_config order by sucursal limit 1) as local, gen_random_uuid() as rep, gen_random_uuid() as prov, gen_random_uuid() as gasto;

-- Permiso
select pg_temp.soy('e2');
select pg_temp.caso('Un Admin sin el permiso no edita', $q$select plan_cuenta_guardar('5.3.01.02', '{"nombre":"Agua x"}')$q$, 'No tenés permiso');
select pg_temp.caso('Un Admin sin el permiso no cambia variable o fijo', $q$select tablero_comportamiento_guardar('locales', 'Alquiler', 'variable')$q$, 'No tenés permiso');
set local role authenticated;
select pg_temp.caso('Nadie escribe la tabla directo', $q$update plan_cuentas set nombre = 'x' where codigo = '5.3.01.02'$q$, 'permission denied');
select pg_temp.caso('Ni la del tablero', $q$update tablero_comportamiento set comportamiento = 'fijo'$q$, 'permission denied');
reset role;
select pg_temp.soy('e1');

-- Agregar
select pg_temp.caso('Agrega una cuenta', $q$select plan_cuenta_guardar(null, '{"padre":"5.3.01","nombre":"  QA  cable ","incluye":"QA","tablero_locales":"Servicios","tablero_fabrica":"Servicios y alquiler"}')$q$);
select pg_temp.ver('Toma número, tipo, rubro y uso del grupo', (select nombre = 'QA cable' and nivel = 4 and imputable and activa and uso_gastos = 'gasto' and rubro_gasto = 'Gastos de funcionamiento'
  and categoria_gasto = 'Servicios' and tipo = 'Resultado · Costo y gasto' from plan_cuentas where codigo = '5.3.01.' || lpad(((select max(right(codigo, 2)::int) from _antes where codigo like '5.3.01.%') + 1)::text, 2, '0')));
create temp table _n as select codigo from plan_cuentas where nombre = 'QA cable';
grant select on _n to authenticated;
select pg_temp.ver('Queda ordenada en su grupo', (select max(p.orden) = (select orden from plan_cuentas where codigo = (select codigo from _n)) from plan_cuentas p where p.codigo like '5.3.01.%') and (select count(distinct orden) = count(*) from plan_cuentas));
select pg_temp.ver('No cambió nada de las demás', not exists (select 1 from _antes a join plan_cuentas p using (codigo) where (a.nombre, a.rubro_gasto, a.categoria_gasto, a.tablero_locales, a.tablero_fabrica, a.uso_gastos)
  is distinct from (p.nombre, p.rubro_gasto, p.categoria_gasto, p.tablero_locales, p.tablero_fabrica, p.uso_gastos)));
select pg_temp.caso('Nombre repetido en el grupo', $q$select plan_cuenta_guardar(null, '{"padre":"5.3.01","nombre":"AGUA","tablero_locales":"Servicios","tablero_fabrica":"Servicios y alquiler"}')$q$, 'Ya hay una');
select pg_temp.caso('Sin línea del Resumen', $q$select plan_cuenta_guardar(null, '{"padre":"5.3.01","nombre":"QA b"}')$q$, 'línea del Resumen');
select pg_temp.caso('Sin nombre', $q$select plan_cuenta_guardar(null, '{"padre":"5.3.01","nombre":" "}')$q$, 'Escribí el nombre');
select pg_temp.caso('No en compras internas', $q$select plan_cuenta_guardar(null, '{"padre":"5.1.04","nombre":"QA b","tablero_locales":"Servicios","tablero_fabrica":"—"}')$q$, 'las maneja el sistema');
select pg_temp.caso('No un rubro', $q$select plan_cuenta_guardar(null, '{"padre":"5","nombre":"QA b"}')$q$, 'no se agregan');
select pg_temp.caso('No debajo de una cuenta', $q$select plan_cuenta_guardar(null, '{"padre":"5.3.01.01","nombre":"QA b"}')$q$, 'Elegí dónde va');
select pg_temp.caso('Agrega una categoría', $q$select plan_cuenta_guardar(null, '{"padre":"5.3","nombre":"QA categoría"}')$q$);
select pg_temp.ver('La categoría no se elige en un gasto', (select nivel = 3 and not imputable and uso_gastos is null and categoria_gasto = 'QA categoría' from plan_cuentas where nombre = 'QA categoría'));
select pg_temp.caso('Fuera de gastos, sin elegirse', $q$select plan_cuenta_guardar(null, '{"padre":"1.2.03","nombre":"QA activo","tablero_locales":"No va al resultado","tablero_fabrica":"No va al resultado"}')$q$);
select pg_temp.ver('… no se elige en Gastos', (select uso_gastos is null from plan_cuentas where nombre = 'QA activo'));

-- Renombrar: el gasto muestra el nombre nuevo y no se toca, tampoco en un mes cerrado
insert into gastos (id, fecha, local, cuenta, monto, forma_pago, estado, origen) select gasto, '2026-01-05', local, '5.3.01.02', 100, 'Efectivo', 'Pendiente de pago', 'manual' from _u;
insert into periodos (periodo, estado) values ('2026-01', 'cerrado') on conflict (periodo) do update set estado = 'cerrado';
select pg_temp.caso('Renombra un rubro con un gasto en un mes cerrado', $q$select plan_cuenta_guardar('5.3', '{"nombre":"QA funcionamiento"}')$q$);
select pg_temp.ver('El gasto muestra el rubro nuevo', (select v.rubro = 'QA funcionamiento' and v.categoria = 'Servicios' from v_gastos_todos v join _u on v.id = _u.gasto));
select pg_temp.ver('Historial: una línea, la del rubro', (select count(*) = 1 from historial_cambios where tabla = 'plan_cuentas' and despues->>'nombre' = 'QA funcionamiento'));
select pg_temp.caso('Deshace el nombre', $q$select plan_cuentas_deshacer(pg_temp.ultimo('5.3'))$q$);
select pg_temp.ver('Volvió el nombre', (select nombre = 'Gastos de funcionamiento' from plan_cuentas where codigo = '5.3') and (select rubro_gasto = 'Gastos de funcionamiento' from plan_cuentas where codigo = '5.3.01.02'));
select pg_temp.caso('Un grupo grande no cambia', $q$select plan_cuenta_guardar('5', '{"nombre":"QA"}')$q$, 'no se cambian');
select pg_temp.caso('Cambia la línea del Resumen', $q$select plan_cuenta_guardar('5.3.01.02', '{"tablero_locales":"Alquiler"}')$q$);
select pg_temp.ver('… y no pierde lo demás', (select tablero_locales = 'Alquiler' and tablero_fabrica = 'Servicios y alquiler' and nombre = 'Agua' and incluye is not null from plan_cuentas where codigo = '5.3.01.02'));

-- Las del sistema
select pg_temp.caso('Del sistema: cambia el nombre', $q$select plan_cuenta_guardar('5.1.04.01', '{"nombre":"QA compras a la fábrica"}')$q$);
select pg_temp.caso('Del sistema: no la línea', $q$select plan_cuenta_guardar('5.1.04.01', '{"tablero_locales":"Alquiler"}')$q$, 'la usa el sistema');
select pg_temp.caso('Del sistema: no se apaga', $q$select plan_cuenta_apagar('5.1.01.01')$q$, 'la usa el sistema');
select pg_temp.caso('Del sistema: no se borra', $q$select plan_cuenta_borrar('1.4.01.03')$q$, 'la usa el sistema');

-- Apagar con usos
insert into gastos_recurrentes (id, nombre, local, cuenta, monto, forma_pago, dia_del_mes, vence_dia, desde, activo) select rep, 'QA plantilla', local, '5.3.01.02', 10, 'Efectivo', 1, 10, '2026-12-01', false from _u;
insert into proveedores (id, nombre, cuenta) select prov, 'QA proveedor plan', '5.3.01.02' from _u;
insert into gastos_fudo_equivalencias (etiqueta, texto, cuenta) values (_gastos_fudo_etiqueta('QA agua fudo', null), 'QA agua fudo', '5.3.01.02');
select pg_temp.caso('Apagar pide a dónde pasan', $q$select plan_cuenta_apagar('5.3.01.02')$q$, 'Elegí a qué cuenta pasan');
select pg_temp.caso('No a sí misma', $q$select plan_cuenta_apagar('5.3.01.02', '5.3.01.02')$q$, 'Elegí otra cuenta');
select pg_temp.caso('No a compras internas', $q$select plan_cuenta_apagar('5.3.01.02', '5.1.04.01')$q$, 'Elegí otra cuenta');
select pg_temp.caso('Apaga y pasa lo que la usaba', $q$select plan_cuenta_apagar('5.3.01.02', '5.3.01.03')$q$);
select pg_temp.ver('Pasaron la regla, la plantilla pausada y el proveedor', (select r.cuenta = '5.3.01.03' and p.cuenta = '5.3.01.03' from _u join gastos_recurrentes r on r.id = rep join proveedores p on p.id = prov)
  and (select cuenta = '5.3.01.03' from gastos_fudo_equivalencias where texto = 'QA agua fudo'));
select pg_temp.ver('El gasto cargado queda igual', (select g.cuenta = '5.3.01.02' from gastos g join _u on g.id = _u.gasto));
select pg_temp.caso('No se elige en un gasto nuevo', $q$insert into gastos (fecha, local, cuenta, monto, forma_pago, estado, origen) select '2026-12-05', local, '5.3.01.02', 1, 'Efectivo', 'Pendiente de pago', 'manual' from _u$q$, 'Elegí otra');
select pg_temp.caso('Deshace: vuelve encendida', $q$select plan_cuentas_deshacer(pg_temp.ultimo('5.3.01.02'))$q$);
select pg_temp.ver('Y vuelven la regla, la plantilla y el proveedor', (select r.cuenta = '5.3.01.02' and p.cuenta = '5.3.01.02' from _u join gastos_recurrentes r on r.id = rep join proveedores p on p.id = prov)
  and (select cuenta = '5.3.01.02' from gastos_fudo_equivalencias where texto = 'QA agua fudo') and (select activa from plan_cuentas where codigo = '5.3.01.02'));

-- Mover y borrar
select pg_temp.caso('No mueve una usada', $q$select plan_cuenta_mover('5.3.01.02', '5.4.01')$q$, 'ya se usó');
select pg_temp.caso('No borra una usada', $q$select plan_cuenta_borrar('5.3.01.02')$q$, 'ya se usó');
select pg_temp.caso('Mueve una sin uso', format($q$select plan_cuenta_mover(%L, '1.2.03')$q$, (select codigo from _n)));
select pg_temp.ver('Cambia de número, tipo y uso', (select padre = '1.2.03' and codigo like '1.2.03.%' and uso_gastos = 'otro_pago' and rubro_gasto = 'Créditos' from plan_cuentas where nombre = 'QA cable'));
select pg_temp.caso('El número que dejó no se repite', $q$select plan_cuenta_guardar(null, '{"padre":"5.3.01","nombre":"QA otra","tablero_locales":"Servicios","tablero_fabrica":"Servicios y alquiler"}')$q$);
select pg_temp.ver('… toma el siguiente', (select codigo > (select codigo from _n) from plan_cuentas where nombre = 'QA otra'));
select pg_temp.caso('Deshace la mudanza', $q$select plan_cuentas_deshacer(pg_temp.ultimo((select codigo from plan_cuentas where nombre = 'QA cable')))$q$);
select pg_temp.ver('Volvió a su número', (select codigo = (select codigo from _n) and uso_gastos = 'gasto' and padre = '5.3.01' from plan_cuentas where nombre = 'QA cable'));
select pg_temp.caso('Borra una sin uso', format('select plan_cuenta_borrar(%L)', (select codigo from _n)));
select pg_temp.caso('Deshace el borrado', format('select plan_cuentas_deshacer(pg_temp.ultimo(%L))', (select codigo from _n)));
select pg_temp.ver('Volvió entera', (select nombre = 'QA cable' and incluye = 'QA' and tablero_locales = 'Servicios' and rubro_gasto = 'Gastos de funcionamiento' from plan_cuentas where codigo = (select codigo from _n)));
select pg_temp.caso('No borra una categoría con cuentas', $q$select plan_cuenta_borrar('5.3.01')$q$, 'tiene cuentas adentro');
select pg_temp.caso('Solo se deshace el último', format('select plan_cuentas_deshacer(%s)', (select min(id) from historial_cambios where tabla = 'plan_cuentas' and registro_id = (select codigo from _n))), 'hubo otro');

-- Variable, fijo o fuera
select pg_temp.caso('Cambia una línea', $q$select tablero_comportamiento_guardar('locales', 'Alquiler', 'variable')$q$);
select pg_temp.caso('Deshace la línea', $q$select plan_cuentas_deshacer(pg_temp.ultimo('locales|Alquiler'))$q$);
select pg_temp.ver('Volvió a fijo', (select comportamiento = 'fijo' from tablero_comportamiento where tablero = 'locales' and agrupacion = 'Alquiler'));
select pg_temp.caso('Las que nunca van al resultado no cambian', $q$select tablero_comportamiento_guardar('locales', 'No va al resultado', 'fijo')$q$, 'siempre queda afuera');

-- Historial
set local role authenticated;
select pg_temp.ver('Quien edita ve el historial, con quién y qué cuenta', (select count(*) > 0 and bool_and(persona = 'QA plan edita' and nombre is not null) from plan_cuentas_cambios()));
select pg_temp.ver('Se deshace uno solo por cuenta', (select count(*) = 1 from plan_cuentas_cambios((select codigo from _n)) where se_deshace));
reset role;
select pg_temp.ver('El de una cuenta que se movió trae también lo de antes', (select count(*) filter (where accion = 'alta') = 2 and count(*) filter (where antes ? 'codigo' and accion = 'edicion') = 2 from plan_cuentas_cambios((select codigo from _n))));
select pg_temp.soy('e2');
select pg_temp.caso('Un Admin sin el permiso no ve el historial', $q$select * from plan_cuentas_cambios()$q$, 'No tenés permiso');

select case when ok then 'OK' else 'FALLA' end as r, n, caso, detalle from _r where not ok
union all select 'TOTAL', count(*)::int, count(*) filter (where ok) || ' bien', count(*) filter (where not ok) || ' mal' from _r;
