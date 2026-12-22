-- Escenarios del doble control de la liquidación (20261222210000). Corre contra DEV en una transacción que se descarta.
-- Para probar la migración antes de aplicarla, anteponerla:
--
--   { echo 'begin;'; cat supabase/migrations/20261222210000_liquidacion_control_posberry.sql; sed 1,/^begin;/d docs/gastos/escenarios-liquidacion-posberry.sql; } > /tmp/x.sql
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f /tmp/x.sql
--
-- Usuarios: qa-tesoreria 77753cb5-… (rol de Ceci, gestiona Tesorería).
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role, anon;
grant usage on sequence _r_n_seq to authenticated, service_role, anon;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
end $$;

-- Sugerencia por nombre.
insert into _r (caso, ok, detalle) select 'sugerido: «Suc. La Unidad» → YA! UNIDAD', _cliente_local_sugerido('Suc. La Unidad') = 'YA! UNIDAD', _cliente_local_sugerido('Suc. La Unidad');
insert into _r (caso, ok, detalle) select 'sugerido: «Suc. Santa Fé» → YA! SANTA FE', _cliente_local_sugerido('Suc. Santa Fé') = 'YA! SANTA FE', _cliente_local_sugerido('Suc. Santa Fé');
insert into _r (caso, ok, detalle) select 'sugerido: «Suc. Ituzaingó» → YA! ITUZAINGO', _cliente_local_sugerido('Suc. Ituzaingó') = 'YA! ITUZAINGO', _cliente_local_sugerido('Suc. Ituzaingó');
insert into _r (caso, ok, detalle) select 'sugerido: «Suc. Saenz Peña» → YA! SAENZ PEÑA', _cliente_local_sugerido('Suc. Saenz Peña') = 'YA! SAENZ PEÑA', _cliente_local_sugerido('Suc. Saenz Peña');
insert into _r (caso, ok, detalle) select 'sugerido: «Facultad (papa)» sin local', _cliente_local_sugerido('Facultad (papa)') is null, coalesce(_cliente_local_sugerido('Facultad (papa)'), 'null');
insert into _r (caso, ok, detalle)
select 'migración: todos los «Suc. …» quedan vinculados', count(*) filter (where local is null) = 0, count(*) filter (where local is null) || ' sin local'
from clientes where es_sucursal and nombre ilike 'Suc.%';

-- Trigger: los nuevos de Posberry llegan vinculados; los que no son sucursal, no.
insert into clientes (nombre, es_sucursal, activo) values ('Suc. Vera', true, false), ('Suc. Inexistente', true, false), ('Suc. Goya', false, false);
insert into _r (caso, ok, detalle)
select 'trigger: alta de sucursal sugiere el local; sin coincidencia o no sucursal queda null',
  bool_and(case nombre when 'Suc. Vera' then local = 'YA! VERA' else local is null end), string_agg(nombre || '=' || coalesce(local, 'null'), ', ')
from clientes where posberry_id is null and nombre in ('Suc. Vera', 'Suc. Inexistente', 'Suc. Goya') and created_at >= now() - interval '1 minute';
update clientes set es_sucursal = true where nombre = 'Suc. Goya' and posberry_id is null and created_at >= now() - interval '1 minute';
insert into _r (caso, ok, detalle)
select 'trigger: pasar a sucursal sugiere el local', local = 'YA! GOYA', coalesce(local, 'null')
from clientes where nombre = 'Suc. Goya' and posberry_id is null and created_at >= now() - interval '1 minute';
-- Un local corregido a mano no se pisa.
update clientes set local = 'YA! CORDOBA' where nombre = 'Suc. Vera' and posberry_id is null and created_at >= now() - interval '1 minute';
update clientes set es_sucursal = false where nombre = 'Suc. Vera' and posberry_id is null and created_at >= now() - interval '1 minute';
update clientes set es_sucursal = true where nombre = 'Suc. Vera' and posberry_id is null and created_at >= now() - interval '1 minute';
insert into _r (caso, ok, detalle)
select 'trigger: no pisa un local elegido a mano', local = 'YA! CORDOBA', coalesce(local, 'null')
from clientes where nombre = 'Suc. Vera' and posberry_id is null and created_at >= now() - interval '1 minute';
delete from clientes where posberry_id is null and nombre in ('Suc. Vera', 'Suc. Inexistente', 'Suc. Goya') and created_at >= now() - interval '1 minute';

-- Un local vinculado sin facturas en la semana: YA! DEPOSITO.
insert into clientes (nombre, es_sucursal, local, activo) values ('QA escenario depósito', true, 'YA! DEPOSITO', false);

select pg_temp.como('77753cb5-e303-4dbe-96c5-77e9b136798a');
set local role authenticated;

do $$
declare v_err text; v_n int; v_tot numeric; v_esp numeric;
begin
  -- Suma de la semana por local igual a la de las facturas (NC resta, anuladas afuera).
  select coalesce(sum(case when es_nc then -total else total end), 0) into v_tot
  from liquidacion_posberry('2026-12-14') where local = 'YA! CORDOBA';
  reset role;
  select coalesce(sum(case when f.es_nc then -f.total else f.total end), 0) into v_esp
  from facturas_venta f join clientes c on c.id = f.cliente_id
  where c.local = 'YA! CORDOBA' and not f.anulada and f.fecha between '2026-12-14' and '2026-12-20';
  set local role authenticated;
  insert into _r (caso, ok, detalle) values ('semana del 14-12: Córdoba suma lo mismo que sus facturas', v_tot = v_esp, v_tot || ' / ' || v_esp);

  select count(*) into v_n from liquidacion_posberry('2026-12-14') where local = 'YA! DEPOSITO' and factura_id is null;
  insert into _r (caso, ok, detalle) values ('local vinculado sin facturas: una fila sin factura', v_n = 1, v_n::text);

  select count(*) into v_n from liquidacion_posberry('2026-12-14') where local is null;
  insert into _r (caso, ok, detalle) values ('clientes sin local no aparecen', v_n = 0, v_n::text);

  begin
    perform * from liquidacion_posberry('2026-12-15');
    insert into _r (caso, ok, detalle) values ('semana que no empieza lunes: error', false, 'pasó');
  exception when others then
    insert into _r (caso, ok, detalle) values ('semana que no empieza lunes: error', sqlerrm like '%lunes%', sqlerrm);
  end;

  -- Tesorería corrige el local a mano (RLS de clientes).
  update clientes set local = 'YA! VERA' where nombre = 'QA escenario depósito';
  get diagnostics v_n = row_count;
  insert into _r (caso, ok, detalle) values ('tesorería cambia el local de un cliente', v_n = 1, v_n::text);
  begin
    update clientes set local = 'NO EXISTE' where nombre = 'QA escenario depósito';
    insert into _r (caso, ok, detalle) values ('local inexistente: error', false, 'pasó');
  exception when foreign_key_violation then
    insert into _r (caso, ok, detalle) values ('local inexistente: error', true, sqlerrm);
  end;
end $$;

reset role;
select pg_temp.como(gen_random_uuid());
set local role authenticated;
do $$
begin
  perform * from liquidacion_posberry('2026-12-14');
  insert into _r (caso, ok, detalle) values ('sin permiso de Tesorería: error', false, 'pasó');
exception when others then
  insert into _r (caso, ok, detalle) values ('sin permiso de Tesorería: error', sqlerrm like '%permiso%', sqlerrm);
end $$;
reset role;

select json_build_object('ok', (select count(*) filter (where ok) from _r), 'total', (select count(*) from _r),
  'fallan', (select json_agg(caso || ': ' || coalesce(detalle, '')) from _r where not ok)) as resultado;
rollback;
