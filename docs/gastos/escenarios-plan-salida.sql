-- La salida copia a producción lo que se editó del plan en QA (docs/salida-2026-12/config.sql, pasos 0, 9b y 10). En una base LOCAL:
--   psql <base> -X -q -v ON_ERROR_STOP=1 -c begin [-f las migraciones que falten] -f docs/gastos/escenarios-plan-salida.sql -c rollback
-- La base hace de producción; «QA» es el mismo plan con cambios.
create temp table _r (n serial, caso text, ok boolean);
insert into auth.users (id, email) values ('00000000-0000-4000-8000-0000000000a1', 'qa-salida@chipacitos.test');
insert into profiles (id, nombre, rol) values ('00000000-0000-4000-8000-0000000000a1', 'Marcos Acosta', 'admin') on conflict (id) do update set nombre = excluded.nombre, rol = 'admin', estado = 'activo';
create temp table config_cambios (n serial, que text, detalle text);
create temp table config_datos as
with p as (select to_jsonb(z) as x from plan_cuentas z
  -- QA: 5.3.01.03 se borró; 5.3.01.05 se movió a 5.4.01.90
  where codigo not in ('5.3.01.03', '5.3.01.05')
), q as (
  select case x->>'codigo'
    when '5.3' then x || '{"nombre":"QA funcionamiento"}'
    when '5.3.01.01' then x || '{"nombre":"QA luz","tablero_locales":"Alquiler"}'
    when '5.3.01.02' then x || '{"activa":false}'   -- en producción la usa una plantilla: pasa a 5.3.01.04
    when '5.3.01.04' then x || '{"nombre":"QA cuatro"}'
    when '5.3.02.01' then x || '{"activa":false}'   -- sin uso
    when '5.3.02.02' then x || '{"activa":false}'   -- la usa un proveedor y no se sabe a cuál pasa
    when '5.4.01.01' then x || '{"nombre":"QA desde QA"}' -- también la cambió una persona en producción
    else x end as x from p
  union all select to_jsonb(z) || '{"codigo":"5.3.01.90","nombre":"QA nueva"}' from plan_cuentas z where codigo = '5.3.01.01'
  union all select to_jsonb(z) || '{"codigo":"5.3.90","nombre":"QA categoría","categoria_gasto":"QA categoría"}' from plan_cuentas z where codigo = '5.3.01'
  union all select to_jsonb(z) || '{"codigo":"5.4.01.90","padre":"5.4.01"}' from plan_cuentas z where codigo = '5.3.01.05'
  -- En producción una persona borró la categoría Préstamos: en QA hay una cuenta nueva adentro, y la usan una regla, un proveedor y un gasto que se repite.
  union all select to_jsonb(z) || '{"codigo":"2.4.01.90","nombre":"QA préstamo nuevo"}' from plan_cuentas z where codigo = '2.4.01.01'
)
select jsonb_build_object('plan', (select jsonb_agg(x) from q), 'pasa_a', '{"5.3.01.02":"5.3.01.04"}'::jsonb,
  'tablero', (select jsonb_agg(case when tablero = 'locales' and agrupacion = 'Alquiler' then to_jsonb(t) || '{"comportamiento":"variable"}' else to_jsonb(t) end) from tablero_comportamiento t),
  'a_mano', '[{"local":"X","fudo_id":"qa-am","cuenta":"5.3.02.01"}]'::jsonb,
  'equivalencias', jsonb_build_array(jsonb_build_object('etiqueta', _gastos_fudo_etiqueta('QA cable fudo', null), 'texto', 'QA cable fudo', 'cuenta', '5.3.01.90'),
    jsonb_build_object('etiqueta', _gastos_fudo_etiqueta('QA cuota fudo', null), 'texto', 'QA cuota fudo', 'cuenta', '2.4.01.90')),
  'razones', '[]'::jsonb, 'cajas', '[]'::jsonb, 'locales', '[]'::jsonb, 'medios', '[]'::jsonb, 'formas', '[]'::jsonb, 'proveedores', '[{"nombre":"QA financiera","cuenta":"2.4.01.90","tipo":"proveedor"}]'::jsonb,
  'vinculos', '[]'::jsonb, 'nombres', '[]'::jsonb, 'recurrentes', jsonb_build_array(jsonb_build_object('nombre', 'QA cuota', 'local', (select sucursal from locales_config order by sucursal limit 1), 'monto', 10, 'monto_variable', false,
    'forma_pago', 'Efectivo', 'dia_del_mes', 1, 'vence_dia', 10, 'vence_mes_siguiente', false, 'desde', '2026-12-01', 'cuenta', '2.4.01.90')), 'clientes', '[]'::jsonb) as d;

-- Producción: una plantilla y un proveedor con cuentas que QA apagó, y una cuenta que cambió una persona.
insert into gastos_recurrentes (nombre, local, cuenta, monto, forma_pago, dia_del_mes, vence_dia, desde)
  select 'QA plantilla', sucursal, '5.3.01.02', 10, 'Efectivo', 1, 10, date_trunc('month', _hoy_ar())::date from locales_config order by sucursal limit 1;
insert into proveedores (nombre, cuenta) values ('QA proveedor salida', '5.3.02.02');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000a1","role":"authenticated"}', true);
update plan_cuentas set nombre = 'QA desde producción' where codigo = '5.4.01.01';
delete from plan_cuentas where codigo like '2.4.01.%';
delete from plan_cuentas where codigo = '2.4.01';

\ir ../salida-2026-12/config.sql

insert into _r (caso, ok) values
  ('Renombra', (select nombre = 'QA luz' and tablero_locales = 'Alquiler' from plan_cuentas where codigo = '5.3.01.01')),
  ('El rubro nuevo baja a sus cuentas', (select bool_and(rubro_gasto = 'QA funcionamiento') from plan_cuentas where codigo like '5.3.%')),
  ('Agrega la cuenta y la categoría', (select count(*) = 2 from plan_cuentas where codigo in ('5.3.01.90', '5.3.90'))),
  ('Borra la que QA borró', not exists (select 1 from plan_cuentas where codigo = '5.3.01.03')),
  ('Mueve la que QA movió', (select count(*) = 1 from plan_cuentas where codigo in ('5.3.01.05', '5.4.01.90'))),
  ('Apaga la que nadie usa', (select not activa from plan_cuentas where codigo = '5.3.02.01')),
  ('Apaga la que usaba una plantilla, y la pasa', (select not activa from plan_cuentas where codigo = '5.3.01.02') and (select cuenta = '5.3.01.04' from gastos_recurrentes where nombre = 'QA plantilla')),
  ('Sin saber a cuál pasa: queda encendida y avisa', (select activa from plan_cuentas where codigo = '5.3.02.02') and exists (select 1 from config_cambios where que like 'OJO: cuenta apagada en QA%' and detalle like '5.3.02.02%')),
  ('No pisa lo que cambió una persona, y avisa', (select nombre = 'QA desde producción' from plan_cuentas where codigo = '5.4.01.01') and exists (select 1 from config_cambios where que like 'OJO: cuenta cambiada en QA y en producción%')),
  ('La línea del Resumen', (select comportamiento = 'variable' from tablero_comportamiento where tablero = 'locales' and agrupacion = 'Alquiler')),
  ('La regla de Fudo apunta a la cuenta nueva', exists (select 1 from gastos_fudo_equivalencias where cuenta = '5.3.01.90')),
  ('En el historial, a nombre del sistema', (select bool_and(usuario is null) from historial_cambios where tabla in ('plan_cuentas', 'tablero_comportamiento') and coalesce(despues->>'nombre', '') <> 'QA desde producción' and registro_id not like '2.4.01%')),
  ('Categoría borrada en producción: no vuelve, ni entra la cuenta nueva que tiene en QA', not exists (select 1 from plan_cuentas where codigo like '2.4.01%') and exists (select 1 from config_cambios where que like 'OJO: cuenta nueva en QA sin copiar%' and detalle like '2.4.01.90%')),
  ('Lo que apunta a esa cuenta no corta la copia, y avisa', (select count(*) = 3 from config_cambios where que like 'OJO%' and detalle like '% 2.4.01.90')),
  ('… el proveedor entra sin cuenta', (select cuenta is null from proveedores where nombre = 'QA financiera')),
  ('Los únicos avisos son esos nueve', (select count(*) = 9 from config_cambios where que like 'OJO%')),
  ('Los que se repiten se siguen generando', (gastos_generar_recurrentes()->>'generados')::int >= 1);

-- Otra vez: no cambia nada más y avisa lo mismo.
create temp table _primera as select * from config_cambios;
truncate config_cambios;
drop table _plan, _plan_tocadas;
drop function pg_temp.proveedor_prod(text, boolean), pg_temp.razon_prod(text, text), pg_temp.caja_prod(text);
\ir ../salida-2026-12/config.sql
insert into _r (caso, ok) values ('Al repetirla, nada más que los mismos avisos', (select count(*) = 9 and bool_and(que like 'OJO%') from config_cambios));

select case when ok then 'OK' else 'FALLA' end as r, n, caso from _r where ok is not true
union all select 'TOTAL', count(*)::int, count(*) filter (where ok) || ' bien, ' || count(*) filter (where ok is not true) || ' mal' from _r;
select n, que, detalle from _primera order by n;
select n, que, detalle from config_cambios order by n;
