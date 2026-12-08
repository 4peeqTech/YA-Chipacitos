-- Escenarios de Gastos y pagos G2: unidades, proveedores, clientes e historial.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh -f docs/gastos/escenarios-g2-maestros.sql
--
-- Antes de aplicar la migración: "begin;" + 20261208130000_gastos_maestros.sql +
-- este archivo sin su "begin;".
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
-- CUIT de prueba válidos que no están en dev: 20-99999990-6 y 20-99999991-4.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role;
grant usage on sequence _r_n_seq to authenticated, service_role;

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

-- 1–3. CUIT
insert into _r (caso, ok, detalle) values
  ('01 CUIT válido con guiones', _cuit_valido('33-71770212-9'), null),
  ('02 CUIT con dígito verificador mal', not _cuit_valido('33-71770212-8'), null),
  ('03 CUIT corto o vacío', not _cuit_valido('2099') and not _cuit_valido(null), null);

-- 4–5. Unidades
insert into _r (caso, ok, detalle)
select '04 tipos de las unidades',
  bool_and(case sucursal when 'YA! FABRICA' then tipo = 'fabrica' when 'CHURROS TUBO' then tipo = 'churreria'
                          when 'YA! DEPOSITO' then tipo = 'deposito' when 'ADMINISTRACION' then tipo = 'administracion'
                          else tipo = 'local' end),
  string_agg(sucursal || '=' || tipo, ', ' order by orden)
from locales_config;
insert into _r (caso, ok, detalle)
select '05 ninguna unidad que no es local tiene cuenta de local (no aparece como sucursal)',
  count(*) = 0, string_agg(sucursal, ', ')
from locales_config where tipo <> 'local' and cuenta_local_id is not null;

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

-- 6–9. Alta rápida de proveedor
do $$
declare
  v_id uuid; p record; e text;
begin
  v_id := proveedores_alta_rapida('  QA Proveedor Rápido ', '20999999906', null);
  select * into p from proveedores where id = v_id;
  insert into _r (caso, ok, detalle) values ('06 alta rápida: activo, a revisar y CUIT con guiones',
    p.a_revisar and p.estado = 'activo' and p.cuit = '20-99999990-6' and p.nombre = 'QA Proveedor Rápido', p.cuit);

  e := pg_temp.err($q$select proveedores_alta_rapida('Otro nombre', '20-99999990-6', null)$q$);
  insert into _r (caso, ok, detalle) values ('07 CUIT repetido: rechazado', e like 'Ya hay un proveedor con el CUIT%', e);

  e := pg_temp.err($q$select proveedores_alta_rapida('QA Malo', '20-99999990-5', null)$q$);
  insert into _r (caso, ok, detalle) values ('08 CUIT inválido: rechazado', e like '%no es válido%', e);

  e := pg_temp.err($q$select proveedores_alta_rapida('QA Sin cuit', null, null)$q$);
  insert into _r (caso, ok, detalle) values ('09 sin CUIT: rechazado', e = 'Falta el CUIT del proveedor.', e);
end $$;

-- 10. Historial: un cambio con motivo deja antes, después y motivo
do $$
declare
  v_id uuid; h record;
begin
  select id into v_id from proveedores where nombre = 'QA Proveedor Rápido';
  perform _motivo('Revisado por Ceci');
  perform proveedores_guardar(v_id, '{"a_revisar": false, "plazo_dias": 30}'::jsonb);
  perform _motivo(null);
  select * into h from historial_cambios where tabla = 'proveedores' and registro_id = v_id::text and accion = 'edicion' order by id desc limit 1;
  insert into _r (caso, ok, detalle) values ('10 historial con antes, después y motivo',
    h.motivo = 'Revisado por Ceci' and h.antes->>'a_revisar' = 'true' and h.despues->>'plazo_dias' = '30'
      and not (h.despues ? 'updated_at') and h.usuario = '37794588-426a-4699-85df-889b6b828e07',
    coalesce(h.despues::text, 'sin fila'));
end $$;

-- 11. Una edición sin cambios no deja fila
do $$
declare
  v_id uuid; n0 int; n1 int;
begin
  select id into v_id from proveedores where nombre = 'QA Proveedor Rápido';
  select count(*) into n0 from historial_cambios where registro_id = v_id::text;
  perform proveedores_guardar(v_id, '{"plazo_dias": 30}'::jsonb);
  select count(*) into n1 from historial_cambios where registro_id = v_id::text;
  insert into _r (caso, ok, detalle) values ('11 update sin cambios: sin fila nueva', n0 = n1, n0 || ' → ' || n1);
end $$;

-- 12. Plazos en cuotas fuera de rango
insert into _r (caso, ok, detalle)
select '12 plazos en cuotas con un 0: rechazado', e like 'Cada plazo%', e
from (select pg_temp.err($q$select proveedores_guardar((select id from proveedores where nombre = 'QA Proveedor Rápido'), '{"plazos_cuotas": [30, 0]}'::jsonb)$q$) e) s;

do $$
declare
  v_id uuid; p record; e text;
begin
  select id into v_id from proveedores where nombre = 'QA Proveedor Rápido';
  perform proveedores_guardar(v_id, '{"plazos_cuotas": [90, 30, 60], "cuenta": null}'::jsonb);
  select * into p from proveedores where id = v_id;
  insert into _r (caso, ok, detalle) values ('12b plazos en cuotas ordenados', p.plazos_cuotas = '{30,60,90}', p.plazos_cuotas::text);
  e := pg_temp.err(format($q$select proveedores_guardar(null, '{"nombre": "QA Otro", "cuit": "20-99999990-6"}'::jsonb)$q$));
  insert into _r (caso, ok, detalle) values ('12c ficha: CUIT repetido rechazado', e like 'Ya hay un proveedor con el CUIT%', e);
  e := pg_temp.err(format($q$select proveedores_guardar(%L, '{"cuenta": "9.9.99"}'::jsonb)$q$, v_id));
  insert into _r (caso, ok, detalle) values ('12d ficha: cuenta que no existe rechazada', e like 'La cuenta%', e);
end $$;

-- 13. Clientes
do $$
declare
  v_id uuid; c record; e text;
begin
  v_id := clientes_alta_rapida('QA Supermax', '20-99999991-4');
  select * into c from clientes where id = v_id;
  insert into _r (caso, ok, detalle) values ('13 alta rápida de cliente', c.a_revisar and c.cuit = '20-99999991-4', c.cuit);
  e := pg_temp.err($q$select clientes_alta_rapida('qa supermax', null)$q$);
  insert into _r (caso, ok, detalle) values ('14 cliente con el mismo nombre: rechazado', e like 'Ya hay un cliente%', e);
  v_id := clientes_alta_rapida('QA Sin CUIT', null);
  insert into _r (caso, ok, detalle) values ('15 cliente sin CUIT: se puede', v_id is not null, null);
end $$;

-- 15b–15c. Archivados (QA menores 1 y 2)
do $$
declare
  v_a uuid; v_b uuid; e text;
begin
  v_a := proveedores_alta_rapida('QA Archivado', '20-99999992-2', null);
  perform proveedores_archivar(v_a, true);
  e := pg_temp.err($q$select proveedores_alta_rapida('qa archivado', '20-99999993-0', null)$q$);
  insert into _r (caso, ok, detalle) values ('15b alta rápida con el nombre de un archivado: pide reactivarlo', e like '%(archivado): reactivalo%', e);
  v_b := proveedores_alta_rapida('QA Nuevo con su CUIT', '20-99999992-2', null);
  e := pg_temp.err(format($q$select proveedores_archivar(%L, false)$q$, v_a));
  insert into _r (caso, ok, detalle) values ('15c reactivar con un CUIT que ya usa otro activo: mensaje claro', e like 'Ya hay un proveedor activo con el CUIT%', e);
end $$;

-- 16–17. Un usuario de local no da de alta proveedores ni clientes
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
insert into _r (caso, ok, detalle)
select '16 local: no da de alta proveedores', e like 'No tenés permiso%', e
from (select pg_temp.err($q$select proveedores_alta_rapida('QA Local', '20-99999991-4', null)$q$) e) s;
insert into _r (caso, ok, detalle)
select '17 local: no da de alta clientes', e like 'No tenés permiso%', e
from (select pg_temp.err($q$select clientes_alta_rapida('QA Local')$q$) e) s;
insert into _r (caso, ok, detalle)
select '18 local: no lee el historial', count(*) = 0, count(*)::text from historial_cambios;

reset role;
select n, caso, ok, detalle from _r order by n;
rollback;
