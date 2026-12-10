-- Escenarios de G9 · reabrir un mes por pedido y acciones reservadas (20261210220000).
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g9-reabrir.sql
--
-- Antes de aplicar las migraciones: "begin;" + 20261210220000_gastos_reabrir_pedido.sql + 20261210230000_gastos_reabrir_pedido_qa.sql
-- + este archivo sin su "begin;".
-- Personas: qa-admin 37794588 (Admin), Gerencia Directiva QA 77e9f130 (hace de dueño: se le da «Reabrir meses»),
-- Gerencia Operativa QA 7ac373f7, Marcos Acosta 370a010b (otro Admin).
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
-- Por id (guardado en _ids): dentro de la transacción now() es el mismo para todos.
create function pg_temp.ped(k text) returns periodos_pedidos language sql as $$
  select * from periodos_pedidos where id = (select id from _ids where _ids.k = ped.k)
$$;
-- Los ajustes actuales de una persona más uno.
create function pg_temp.ajustes_mas(p uuid, p_permiso text, p_efecto text) returns jsonb language sql as $$
  select coalesce(jsonb_agg(jsonb_build_object('permiso', permiso, 'efecto', efecto)), '[]'::jsonb)
         || jsonb_build_array(jsonb_build_object('permiso', p_permiso, 'efecto', p_efecto))
  from persona_permisos where persona_id = p
$$;

-- El «dueño» de las pruebas: Gerencia Directiva QA con «Reabrir meses» y «Gestionar usuarios».
insert into persona_permisos (persona_id, permiso, efecto) values
  ('77e9f130-1008-4934-97d1-08c859e7830b', 'gastos.reabrir_mes', 'agregar'),
  ('77e9f130-1008-4934-97d1-08c859e7830b', 'usuarios.gestionar', 'agregar')
on conflict do nothing;

insert into _r (caso, ok, detalle) values
  ('01 dos acciones reservadas y «Cerrar meses» en el rol Admin',
   (select count(*) from permisos_catalogo where reservada) = 2
     and exists (select 1 from rol_permisos where rol_key = 'admin' and permiso = 'gastos.cerrar_mes'), null),
  ('02 Admin cierra y no reabre; el dueño reabre y no cierra',
   persona_tiene_permiso('37794588-426a-4699-85df-889b6b828e07', 'gastos.cerrar_mes')
     and not persona_tiene_permiso('37794588-426a-4699-85df-889b6b828e07', 'gastos.reabrir_mes')
     and persona_tiene_permiso('77e9f130-1008-4934-97d1-08c859e7830b', 'gastos.reabrir_mes')
     and not persona_tiene_permiso('77e9f130-1008-4934-97d1-08c859e7830b', 'gastos.cerrar_mes'), null),
  ('03 el acceso de Admin (menú) trae Cerrar y no Reabrir',
   (_acceso_json('37794588-426a-4699-85df-889b6b828e07')->'permisos') ? 'gastos.cerrar_mes'
     and not (_acceso_json('37794588-426a-4699-85df-889b6b828e07')->'permisos') ? 'gastos.reabrir_mes', null);

-- Una reservada no va en un rol.
do $$
declare e text;
begin
  e := pg_temp.err($q$insert into rol_permisos (rol_key, permiso) values ('gerencia_directiva', 'gastos.reabrir_mes')$q$);
  insert into _r (caso, ok, detalle) values ('04 «Reabrir meses» no se da por rol', e like '%se da por persona, no por rol%', e);
end $$;

-- Admin: cierra, no reabre, pide.
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
do $$
declare e text; j jsonb;
begin
  perform periodos_cerrar('2026-10');
  e := pg_temp.err($q$select periodos_reabrir('2026-10', 'quiero')$q$);
  insert into _r (caso, ok, detalle) values ('05 Admin sin «Reabrir meses» no reabre', e like 'Solo quien tiene «Reabrir meses» reabre un mes%', e);
  e := pg_temp.err($q$select periodos_pedir_reabrir('2026-10', '  ')$q$);
  insert into _r (caso, ok, detalle) values ('06 pedir sin motivo: rechazado', e like 'Contá por qué hay que reabrir%', e);
  e := pg_temp.err($q$select periodos_pedir_reabrir('2026-11', 'x')$q$);
  insert into _r (caso, ok, detalle) values ('07 pedir un mes abierto: rechazado', e like 'El mes 2026-11 no está cerrado%', e);
  j := periodos_pedir_reabrir('2026-10', 'QA llegó tarde la factura de la luz');
  insert into _ids values ('p1', (j->>'id')::uuid);
  insert into _r (caso, ok, detalle) values ('08 pedir con motivo: queda pendiente y avisa a quien reabre',
    (select estado from periodos_pedidos where id = (j->>'id')::uuid) = 'pendiente' and j->'avisar' ? '77e9f130-1008-4934-97d1-08c859e7830b'
      and not j->'avisar' ? '37794588-426a-4699-85df-889b6b828e07', j::text);
  e := pg_temp.err($q$select periodos_pedir_reabrir('2026-10', 'otra vez')$q$);
  insert into _r (caso, ok, detalle) values ('09 un solo pedido pendiente por mes', e like 'Ya hay un pedido para reabrir 2026-10%', e);
  insert into _r (caso, ok, detalle) values ('10 la lista de meses muestra el pedido, como propio',
    exists (select 1 from periodos_listar() l where l.periodo = '2026-10' and l.pedido_estado = 'pendiente' and l.pedido_mio), null);
end $$;

-- Gerencia Operativa (no Admin) no cierra ni pide ni cancela pedidos ajenos.
select pg_temp.como('7ac373f7-c014-4314-878e-c963f545b8b4');
do $$
declare e text;
begin
  e := pg_temp.err($q$select periodos_pedir_reabrir('2026-10', 'x')$q$);
  insert into _r (caso, ok, detalle) values ('11 sin «Cerrar meses» no se pide', e like 'No tenés permiso para pedir%', e);
  e := pg_temp.err(format($q$select periodos_pedido_cancelar(%L)$q$, (select id from _ids where k = 'p1')));
  insert into _r (caso, ok, detalle) values ('12 un pedido ajeno no se cancela', e like 'El pedido ya no está pendiente o no es tuyo%', e);
end $$;

-- El dueño: ve el pedido, no reabre sin motivo, dice que no.
select pg_temp.como('77e9f130-1008-4934-97d1-08c859e7830b');
do $$
declare e text; j jsonb; n int;
begin
  insert into _r (caso, ok, detalle) values ('13 el dueño ve los meses y el pedido (no como propio)',
    exists (select 1 from periodos_listar() l where l.periodo = '2026-10' and l.pedido_estado = 'pendiente' and not l.pedido_mio
              and l.pedido_motivo = 'QA llegó tarde la factura de la luz'), null);
  e := pg_temp.err($q$select periodos_cerrar('2026-09')$q$);
  insert into _r (caso, ok, detalle) values ('14 el dueño no cierra (no es Admin ni tiene «Cerrar meses»)', e like 'No tenés permiso para cerrar%', e);
  e := pg_temp.err(format($q$select periodos_pedido_responder(%L, false, '')$q$, (select id from _ids where k = 'p1')));
  insert into _r (caso, ok, detalle) values ('15 «No reabrir» pide el motivo', e like 'Contá por qué no se reabre%', e);
  j := periodos_pedido_responder((select id from _ids where k = 'p1'), false, 'QA pasala a noviembre');
  insert into _r (caso, ok, detalle) values ('16 «No reabrir»: el mes sigue cerrado y avisa a quien pidió',
    _periodo_cerrado('2026-10') and (pg_temp.ped('p1')).estado = 'rechazado'
      and j->'avisar' ? '37794588-426a-4699-85df-889b6b828e07', j::text);
  select count(*) into n from historial_cambios where tabla = 'periodos';
  insert into _r (caso, ok, detalle) values ('17 el dueño ve el historial de los meses', n > 0, n::text);
end $$;

-- Admin ve el «no», pide otra vez y cancela; pide de nuevo.
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
do $$
declare j jsonb;
begin
  insert into _r (caso, ok, detalle) values ('18 quien pidió ve el «no» con su motivo',
    exists (select 1 from periodos_listar() l where l.periodo = '2026-10' and l.pedido_estado = 'rechazado' and l.pedido_respuesta = 'QA pasala a noviembre'), null);
  j := periodos_pedir_reabrir('2026-10', 'QA segundo pedido');
  insert into _ids values ('p2', (j->>'id')::uuid);
  perform periodos_pedido_cancelar((j->>'id')::uuid);
  insert into _r (caso, ok, detalle) values ('19 quien pidió lo cancela', (pg_temp.ped('p2')).estado = 'cancelado', null);
  j := periodos_pedir_reabrir('2026-10', 'QA tercer pedido');
  insert into _ids values ('p3', (j->>'id')::uuid);
end $$;

-- El dueño reabre: aprobado, mes abierto, motivo en el historial.
select pg_temp.como('77e9f130-1008-4934-97d1-08c859e7830b');
do $$
declare j jsonb; x periodos%rowtype;
begin
  j := periodos_pedido_responder((select id from _ids where k = 'p3'), true, null);
  select * into x from periodos where periodo = '2026-10';
  insert into _r (caso, ok, detalle) values ('20 «Reabrir»: aprobado, mes abierto con el motivo del pedido',
    x.estado = 'abierto' and x.motivo = 'QA tercer pedido' and x.reabierto_por = '77e9f130-1008-4934-97d1-08c859e7830b'
      and (pg_temp.ped('p3')).estado = 'aprobado' and j->'avisar' ? '37794588-426a-4699-85df-889b6b828e07', j::text);
end $$;

-- Reabrir directo con un pedido pendiente lo da por aprobado.
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
do $$ begin perform periodos_cerrar('2026-10'); insert into _ids values ('p4', (periodos_pedir_reabrir('2026-10', 'QA cuarto pedido')->>'id')::uuid); end $$;
select pg_temp.como('77e9f130-1008-4934-97d1-08c859e7830b');
do $$
declare j jsonb;
begin
  j := periodos_reabrir('2026-10', 'QA lo reabro yo');
  insert into _r (caso, ok, detalle) values ('21 reabrir directo aprueba el pedido pendiente y avisa',
    not _periodo_cerrado('2026-10') and (pg_temp.ped('p4')).estado = 'aprobado'
      and (pg_temp.ped('p4')).respuesta = 'QA lo reabro yo' and j->'avisar' ? '37794588-426a-4699-85df-889b6b828e07', j::text);
end $$;

-- Dar y sacar las reservadas.
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
do $$
declare e text;
begin
  e := pg_temp.err(format($q$select persona_guardar_acceso('7ac373f7-c014-4314-878e-c963f545b8b4', 'gerencia_operativa', %L::jsonb, '{}', null)$q$,
         pg_temp.ajustes_mas('7ac373f7-c014-4314-878e-c963f545b8b4', 'gastos.reabrir_mes', 'agregar')));
  insert into _r (caso, ok, detalle) values ('22 Admin no da «Reabrir meses» (no la tiene)', e like 'Solo quien tiene "Reabrir meses" la puede dar o sacar%', e);
  e := pg_temp.err($q$select persona_guardar_acceso('370a010b-c0ad-4b48-ab8d-826189f96b46', 'admin', '[{"permiso": "gastos.reabrir_mes", "efecto": "agregar"}]'::jsonb, '{}', null)$q$);
  insert into _r (caso, ok, detalle) values ('23 ni a otro Admin', e like 'Solo quien tiene "Reabrir meses"%', e);
  e := pg_temp.err(format($q$select persona_guardar_acceso('7ac373f7-c014-4314-878e-c963f545b8b4', 'gerencia_operativa', %L::jsonb, '{}', null)$q$,
         pg_temp.ajustes_mas('7ac373f7-c014-4314-878e-c963f545b8b4', 'gastos.cerrar_mes', 'agregar')));
  insert into _r (caso, ok, detalle) values ('24 «Cerrar meses» no se da a quien no es Admin', e like '%es solo de Admin%', e);
  perform persona_guardar_acceso('370a010b-c0ad-4b48-ab8d-826189f96b46', 'admin', '[{"permiso": "gastos.cerrar_mes", "efecto": "quitar"}]'::jsonb, '{}', null);
  insert into _r (caso, ok, detalle) values ('25 a otro Admin se le quita «Cerrar meses»',
    not persona_tiene_permiso('370a010b-c0ad-4b48-ab8d-826189f96b46', 'gastos.cerrar_mes')
      and persona_tiene_permiso('370a010b-c0ad-4b48-ab8d-826189f96b46', 'gastos.pagar'), null);
  perform persona_guardar_acceso('370a010b-c0ad-4b48-ab8d-826189f96b46', 'admin', '[]'::jsonb, '{}', null);
  insert into _r (caso, ok, detalle) values ('26 y se le devuelve', persona_tiene_permiso('370a010b-c0ad-4b48-ab8d-826189f96b46', 'gastos.cerrar_mes'), null);
  perform persona_guardar_acceso('370a010b-c0ad-4b48-ab8d-826189f96b46', 'admin', '[{"permiso": "gastos.cerrar_mes", "efecto": "quitar"}]'::jsonb, '{}', null);
end $$;
select pg_temp.como('370a010b-c0ad-4b48-ab8d-826189f96b46');
do $$
declare e text;
begin
  e := pg_temp.err($q$select periodos_cerrar('2026-09')$q$);
  insert into _r (caso, ok, detalle) values ('27 un Admin sin «Cerrar meses» no cierra', e like 'No tenés permiso para cerrar%', e);
end $$;

-- El dueño sí la da (tiene «Reabrir meses» y gestiona usuarios).
select pg_temp.como('77e9f130-1008-4934-97d1-08c859e7830b');
do $$
declare e text;
begin
  e := pg_temp.err(format($q$select persona_guardar_acceso('7ac373f7-c014-4314-878e-c963f545b8b4', 'gerencia_operativa', %L::jsonb, '{}', null)$q$,
         pg_temp.ajustes_mas('7ac373f7-c014-4314-878e-c963f545b8b4', 'gastos.reabrir_mes', 'agregar')));
  insert into _r (caso, ok, detalle) values ('28 el dueño da «Reabrir meses»',
    e is null and persona_tiene_permiso('7ac373f7-c014-4314-878e-c963f545b8b4', 'gastos.reabrir_mes'), e);
end $$;

-- Un pedido cancelado no se responde (20261210230000).
do $$
declare e text;
begin
  e := pg_temp.err(format($q$select periodos_pedido_responder(%L, false, 'tarde')$q$, (select id from _ids where k = 'p2')));
  insert into _r (caso, ok, detalle) values ('29 un pedido cancelado no se responde', e like 'El pedido ya no está pendiente%' and (pg_temp.ped('p2')).estado = 'cancelado', e);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
