-- Escenarios de Clasificar Fudo por permiso (20261222140000). Corre contra DEV en una transacción que se descarta.
-- Para probar la migración antes de aplicarla, anteponerla:
--
--   cat supabase/migrations/20261222140000_clasificar_fudo_tesoreria.sql docs/gastos/escenarios-clasificar-tesoreria.sql > /tmp/x.sql
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f /tmp/x.sql
--
-- Usuarios: qa-admin 37794588-…, qa-tesoreria 77753cb5-… (rol de Ceci), qa-gerencia-directiva 77e9f130-…
-- (ve Gastos, no clasifica), qa-fabrica b716e74f-… (sin Gastos).
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role, anon;
grant usage on sequence _r_n_seq to authenticated, service_role, anon;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
end $$;

-- Una regla y un intento de sincronización conocidos, para no depender de lo que haya en la base.
insert into gastos_fudo_equivalencias (etiqueta, texto, cuenta)
select 'qa escenario clasificar', 'QA escenario clasificar', (select codigo from plan_cuentas where codigo like '5.%' and imputable limit 1)
on conflict (etiqueta) do nothing;
insert into gastos_fudo_sync (local, ok, error, origen)
select sucursal, false, 'QA escenario error', 'boton' from locales_config where tiene_fudo and activo is not false limit 1;

set local role authenticated;

do $$
declare n_et int; n_eq int; n_st int; n_sy int; n_err int;
begin
  -- Rol de Ceci (Administración y Tesorería): ve etiquetas, reglas y estado.
  perform pg_temp.como('77753cb5-e303-4dbe-96c5-77e9b136798a');
  select count(*) into n_et from gastos_fudo_etiquetas();
  select count(*) into n_eq from gastos_fudo_equivalencias;
  select count(*), count(*) filter (where ultimo_error = 'QA escenario error') into n_st, n_err from gastos_fudo_estado();
  select count(*) into n_sy from gastos_fudo_sync;
  insert into _r (caso, ok, detalle) values ('01 Tesorería ve las etiquetas de Fudo', n_et > 0, n_et::text);
  insert into _r (caso, ok, detalle) values ('02 Tesorería ve las reglas', n_eq > 0, n_eq::text);
  insert into _r (caso, ok, detalle) values ('03 Tesorería ve el estado y el aviso de error', n_st > 0 and n_err = 1, n_st || ' / ' || n_err);
  insert into _r (caso, ok, detalle) values ('04 Tesorería lee los intentos de sincronización', n_sy > 0, n_sy::text);

  -- Admin: igual que antes.
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
  insert into _r (caso, ok, detalle) select '05 Admin ve las etiquetas', count(*) = n_et, count(*)::text from gastos_fudo_etiquetas();
  insert into _r (caso, ok, detalle) select '06 Admin ve las reglas', count(*) = n_eq, count(*)::text from gastos_fudo_equivalencias;

  -- Gerencia Directiva: ve Gastos (estado y reglas por _gastos_ver) pero no la pantalla Clasificar.
  perform pg_temp.como('77e9f130-1008-4934-97d1-08c859e7830b');
  insert into _r (caso, ok, detalle) select '07 Directiva no ve etiquetas (no clasifica)', count(*) = 0, count(*)::text from gastos_fudo_etiquetas();
  insert into _r (caso, ok, detalle) select '08 Directiva ve el estado (ve Gastos)', count(*) = n_st, count(*)::text from gastos_fudo_estado();

  -- Fábrica: sin Gastos ni Clasificar, no ve nada.
  perform pg_temp.como('b716e74f-91c7-4fa7-a8e0-aab0ff2de18d');
  insert into _r (caso, ok, detalle) select '09 Fábrica no ve etiquetas', count(*) = 0, count(*)::text from gastos_fudo_etiquetas();
  insert into _r (caso, ok, detalle) select '10 Fábrica no ve reglas', count(*) = 0, count(*)::text from gastos_fudo_equivalencias;
  insert into _r (caso, ok, detalle) select '11 Fábrica no ve el estado', count(*) = 0, count(*)::text from gastos_fudo_estado();
  insert into _r (caso, ok, detalle) select '12 Fábrica no ve los intentos', count(*) = 0, count(*)::text from gastos_fudo_sync;
end $$;

reset role;
select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
