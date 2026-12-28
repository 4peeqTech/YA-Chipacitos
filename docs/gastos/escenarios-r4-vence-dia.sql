-- R4 (reunión con Ceci, 23-12): los gastos que se repiten se crean el día 1 y vencen el día elegido.
-- Cómo se convierten los que ya estaban, qué gasto se crea y que la Proyección y la lista digan lo mismo.
-- Corre contra la base de prueba, con 20261230120000 aplicada, en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -o json -f docs/gastos/escenarios-r4-vence-dia.sql
--
-- Usuarios: qa-tesoreria 77753cb5-e303-4dbe-96c5-77e9b136798a y qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
begin;
set local lock_timeout = '5s';
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated;
grant usage on sequence _r_n_seq to authenticated;
create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

-- 1. De «día + N días» a «vence el día»: el vencimiento de ese mes no se mueve.
insert into _r (caso, ok, detalle)
select 'Conversión: ' || x.caso, (c.dia, c.siguiente) is not distinct from (x.dia, x.sig), c.dia || ' ' || c.siguiente
from (values ('23 + 5 días', date '2027-01-01', 23, 5, 28, false), ('28 + 10 días cruza de mes', '2027-01-01', 28, 10, 7, true),
             ('día 31 sin plazo sigue siendo 31', '2027-02-01', 31, null, 31, false), ('31 en febrero + 5', '2027-02-01', 31, 5, 5, true),
             ('más allá del mes siguiente: no se puede', '2027-01-01', 10, 60, null, null)) x(caso, mes, d, n, dia, sig)
left join lateral _gastos_vence_convertir(x.mes, x.d, x.n) c on true;
insert into _r (caso, ok, detalle)
select 'Un 31 en un mes corto vence el último día', _gastos_vence_del_periodo('2027-01-01', 31, true) = '2027-02-28', _gastos_vence_del_periodo('2027-01-01', 31, true)::text;

-- 2. Alta por Tesorería, desde mitad del mes que viene.
create temp table _p as
  select date_trunc('month', _hoy_ar() + interval '1 month')::date as mes,
         (select sucursal from locales_config where activo is not false order by 1 limit 1) as local,
         (select codigo from plan_cuentas where _gastos_cuenta_valida(codigo) order by 1 limit 1) as cuenta,
         (select id from proveedores order by nombre limit 1) as proveedor,
         (select nombre from formas_pago where tipo = 'transferencia' limit 1) as forma, null::uuid as id;
grant all on _p to authenticated;
select pg_temp.como('77753cb5-e303-4dbe-96c5-77e9b136798a');
update _p set id = gastos_recurrente_guardar(p_nombre => 'QA R4 escenario', p_local => local, p_cuenta => cuenta, p_proveedor_id => proveedor,
  p_monto => 1000, p_forma_pago => forma, p_vence_dia => 10, p_vence_mes_siguiente => true, p_desde => mes + 14);
insert into _r (caso, ok, detalle)
select 'La lista dice el vencimiento del primer mes', v.proximo = (mes + interval '1 month')::date + 9, v.proximo::text from _p join v_gastos_recurrentes v using (id);
insert into _r (caso, ok, detalle)
select 'La Proyección, el mismo y una sola vez', count(*) filter (where f.fecha = (p.mes + interval '1 month')::date + 9) = 1, string_agg(f.fecha::text, ', ' order by f.fecha)
from _p p join tesoreria_proyeccion_fuentes(_hoy_ar() + 100) f on f.tipo = 'recurrente' and f.ref_id = p.id;

-- 3. El gasto se crea el día 1, no antes, y una sola vez.
select gastos_generar_recurrentes((select mes - 1 from _p));
insert into _r (caso, ok) select 'El día anterior todavía no se crea', not exists (select 1 from gastos g join _p p on g.recurrente_id = p.id);
select gastos_generar_recurrentes((select mes from _p));
select gastos_generar_recurrentes((select mes from _p));
insert into _r (caso, ok, detalle)
select 'El día 1 se crea uno, con esa fecha y su vencimiento', count(*) = 1 and bool_and(g.fecha = p.mes and g.fecha_vencimiento = (p.mes + interval '1 month')::date + 9),
       string_agg(g.fecha || ' ' || g.fecha_vencimiento, ', ') from gastos g join _p p on g.recurrente_id = p.id;

-- 4. Validaciones y permisos.
do $$ begin
  perform gastos_recurrente_guardar(p_nombre => 'QA', p_local => local, p_cuenta => cuenta, p_proveedor_id => proveedor, p_monto => 1, p_forma_pago => forma, p_vence_dia => 32, p_desde => mes) from _p;
  insert into _r (caso, ok) values ('Día 32 rechazado', false);
exception when others then insert into _r (caso, ok, detalle) values ('Día 32 rechazado', sqlerrm like '%1 al 31%', sqlerrm); end $$;
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$ begin
  perform gastos_recurrente_guardar(p_nombre => 'QA', p_vence_dia => 5);
  insert into _r (caso, ok) values ('Un local no puede guardar', false);
exception when others then insert into _r (caso, ok, detalle) values ('Un local no puede guardar', sqlerrm like '%No tenés permiso%', sqlerrm); end $$;

reset role;
select json_agg(json_build_object('ok', ok, 'caso', caso, 'detalle', detalle) order by n) as resultado from _r;
rollback;
