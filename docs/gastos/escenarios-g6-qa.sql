-- Escenarios del QA de G6: el historial de los cheques con solo «tesoreria.gestionar».
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g6-qa.sql
--
-- Antes de aplicar la migración, el caso 02 tiene que FALLAR: "begin;" + escenario sin su "begin;".
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role, anon;
grant usage on sequence _r_n_seq to authenticated, service_role, anon;
create temp table _ch (id uuid);
grant all on _ch to authenticated;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

-- Local QA pasa a tener solo «tesoreria.gestionar» (con el área de esa acción).
insert into rol_areas (rol_key, area)
select pr.rol, c.area from profiles pr, permisos_catalogo c
where pr.id = '93b4b0a1-a7c2-4932-a17e-9be77de9dc60' and c.clave = 'tesoreria.gestionar' and c.area is not null
on conflict do nothing;
delete from persona_permisos where persona_id = '93b4b0a1-a7c2-4932-a17e-9be77de9dc60'
  and permiso in ('tesoreria.gestionar', 'tesoreria.ver', 'gastos.pagar');
insert into persona_permisos (persona_id, permiso, efecto) values
  ('93b4b0a1-a7c2-4932-a17e-9be77de9dc60', 'tesoreria.gestionar', 'agregar'),
  ('93b4b0a1-a7c2-4932-a17e-9be77de9dc60', 'tesoreria.ver', 'quitar'),
  ('93b4b0a1-a7c2-4932-a17e-9be77de9dc60', 'gastos.pagar', 'quitar');

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
-- Desde G7 el cheque entra a la cartera con un cobro.
do $$
declare v uuid;
begin
  v := cobros_registrar(
    jsonb_build_object('fecha', '2026-12-03', 'cliente_id', clientes_alta_rapida('QA G6 Historial', null), 'unidad', 'YA! FABRICA', 'forma', 'Cheque de terceros'),
    '[{"numero": "QA-H1", "banco": "Banco QA", "importe": 1000, "fecha_cobro": "2026-12-20"}]'::jsonb);
  insert into _ch select id from cheques where cobro_id = v;
end $$;

select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
insert into _r (caso, ok, detalle) values
  ('01 Local QA con solo gestionar: tiene tesorería (gestionar sí, ver no)',
   tiene_permiso('tesoreria.gestionar') and not tiene_permiso('tesoreria.ver'),
   tiene_permiso('tesoreria.gestionar')::text || ' / ' || tiene_permiso('tesoreria.ver')::text),
  ('02 ve el historial del cheque',
   (select count(*) from historial_cambios where tabla = 'cheques' and registro_id = (select id::text from _ch)) > 0,
   (select count(*) from historial_cambios where tabla = 'cheques' and registro_id = (select id::text from _ch))::text);

select set_config('role', 'postgres', true);
delete from persona_permisos where persona_id = '93b4b0a1-a7c2-4932-a17e-9be77de9dc60' and permiso in ('tesoreria.gestionar', 'tesoreria.ver', 'gastos.pagar');
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
insert into _r (caso, ok, detalle) values
  ('03 sin esas acciones, Local QA no ve el historial',
   (select count(*) from historial_cambios where tabla = 'cheques' and registro_id = (select id::text from _ch)) = 0, null);

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
