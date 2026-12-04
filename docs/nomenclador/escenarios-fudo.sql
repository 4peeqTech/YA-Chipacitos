-- Escenarios de Nomenclador v2 · T1 (Fudo por local): mudanza de los códigos
-- de Fudo, estados, decidir, sugerencias y acceso.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/nomenclador/escenarios-fudo.sql
--
-- Para probar antes de aplicar la migración: armar un archivo con "begin;",
-- el contenido de 20261204180000_nomenclador_fudo_por_local.sql y este archivo
-- sin su "begin;".
--
-- Devuelve una fila por caso (ok = true/false). Usuarios de dev:
--   qa-admin  37794588-426a-4699-85df-889b6b828e07
--   qa-local  93b4b0a1-a7c2-4932-a17e-9be77de9dc60 (sin el módulo)
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated;
grant usage on sequence _r_n_seq to authenticated;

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

create function pg_temp.item(p_codigo text) returns uuid language sql as $$
  select id from public.nomenclador_items where codigo = p_codigo
$$;

-- Como dueño de la base: la mudanza, el check y los productos de prueba.
do $$
declare
  e text;
begin
  -- 1. Mudanza
  insert into _r (caso, ok, detalle) select '1a Fudo ya no está en externos',
    not exists (select 1 from nomenclador_externos where sistema <> 'posberry'), null;
  insert into _r (caso, ok, detalle) select '1b los códigos de Fudo pasaron a San Lorenzo',
    count(*) filter (where local = 'YA! SAN LORENZO') >= 120,
    count(*) || ' filas: ' || count(*) filter (where estado = 'vinculado') || ' vinculadas, '
      || count(*) filter (where estado = 'no_controla') || ' no se controla, '
      || count(*) filter (where estado = 'nuevo') || ' nuevas'
  from fudo_catalogo;
  insert into _r (caso, ok, detalle) select '1c vinculados solo a ítems activos',
    not exists (select 1 from fudo_catalogo c join nomenclador_items i on i.id = c.item_id where i.estado <> 'activo'), null;

  -- 2. Check de estado
  e := pg_temp.err($q$insert into fudo_catalogo (local, fudo_id, nombre, estado) values ('YA! CORDOBA', 'zz-1', 'x', 'vinculado')$q$);
  insert into _r (caso, ok, detalle) values ('2a vinculado sin ítem', e like '%fudo_catalogo_vinculo%', e);
  e := pg_temp.err(format($q$insert into fudo_catalogo (local, fudo_id, nombre, estado, item_id) values ('YA! CORDOBA', 'zz-2', 'x', 'no_controla', %L)$q$, pg_temp.item('PV-0004')));
  insert into _r (caso, ok, detalle) values ('2b no se controla con ítem', e like '%fudo_catalogo_vinculo%', e);
  e := pg_temp.err($q$insert into fudo_catalogo (local, fudo_id, nombre) values ('NO EXISTE', 'zz-3', 'x')$q$);
  insert into _r (caso, ok, detalle) values ('2c local que no existe', e like '%foreign key%', e);

  -- 3. Normalizar nombres
  insert into _r (caso, ok, detalle) values ('3a sin tildes ni espacios de más',
    _fudo_normalizar('  Kg.  MAÍZ CONG. ') = 'kg. maiz cong.', _fudo_normalizar('  Kg.  MAÍZ CONG. '));
  insert into _r (caso, ok, detalle) values ('3b base sin descuento ni P YA',
    _fudo_nombre_base('Kg. CLASICOS CONG. (-10% DESCUENTO)') = 'kg. clasicos cong.'
    and _fudo_nombre_base('1/2 Kg. CLASICOS CONG. (- 20% DESCUENTO)') = '1/2 kg. clasicos cong.'
    and _fudo_nombre_base('P YA 1/2 Kg. CHEDDAR CONG.') = '1/2 kg. cheddar cong.',
    _fudo_nombre_base('1/2 Kg. CLASICOS CONG. (- 20% DESCUENTO)'));

  -- Productos de prueba (IDs zz-…, que no existen en Fudo): el mismo ID es
  -- otro producto según el local, como el 102 real.
  insert into fudo_catalogo (local, fudo_id, nombre) values
    ('YA! CORDOBA',  'zz-102', 'Kg. CHEDDAR CONG.'),
    ('YA! PARAGUAY', 'zz-102', 'Kg. CHEDDAR HORNEADOS'),
    ('YA! IRIGOYEN', 'zz-102', 'Kg. CHEDDAR HORNEADOS'),
    ('YA! PARAGUAY', 'zz-9', '1/2 Kg. CLASICOS CONG. (- 20% DESCUENTO)'),
    ('YA! PARAGUAY', 'zz-8', 'zz producto que nadie conoce'),
    ('YA! SAN LORENZO', 'zz-7', 'zz CAFÉ DE PRUEBA'),
    ('YA! CORDOBA',  'zz-7', 'zz CAFE DE PRUEBA');
  update fudo_catalogo set estado = 'no_controla' where local = 'YA! SAN LORENZO' and fudo_id = 'zz-7';
end $$;

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  e text; v_n int; s record;
begin
  -- 4. Sugerencias
  select * into s from nomenclador_fudo_sugerencias() where local = 'YA! CORDOBA' and fudo_id = 'zz-102';
  insert into _r (caso, ok, detalle) values ('4a mismo nombre en otro local (Córdoba 102 → como San Lorenzo 102)',
    s.item_id = (select item_id from fudo_catalogo where local = 'YA! SAN LORENZO' and fudo_id = '102'), s.motivo);
  select * into s from nomenclador_fudo_sugerencias() where local = 'YA! PARAGUAY' and fudo_id = 'zz-102';
  insert into _r (caso, ok, detalle) values ('4b mismo nombre con otro ID (Paraguay 102 → San Lorenzo 104)',
    s.item_id = (select item_id from fudo_catalogo where local = 'YA! SAN LORENZO' and fudo_id = '104'), s.motivo);
  select * into s from nomenclador_fudo_sugerencias() where local = 'YA! PARAGUAY' and fudo_id = 'zz-9';
  insert into _r (caso, ok, detalle) values ('4c variante con descuento → el ítem sin descuento',
    s.item_id = (select item_id from fudo_catalogo where local = 'YA! SAN LORENZO' and fudo_id = '32'), s.motivo);
  select * into s from nomenclador_fudo_sugerencias() where local = 'YA! CORDOBA' and fudo_id = 'zz-7';
  insert into _r (caso, ok, detalle) values ('4e no se controla en otro local → sugerir no se controla',
    s.estado = 'no_controla' and s.item_id is null, s.motivo);
  select * into s from nomenclador_fudo_sugerencias() where local = 'YA! PARAGUAY' and fudo_id = 'zz-102';
  insert into _r (caso, ok, detalle) values ('4f la sugerencia de vincular trae estado vinculado', s.estado = 'vinculado', s.estado);
  insert into _r (caso, ok, detalle) values ('4d sin sugerencia',
    not exists (select 1 from nomenclador_fudo_sugerencias() where fudo_id = 'zz-8'), null);

  -- 5. Vincular una fila en dos locales sin tocar el otro 102
  v_n := nomenclador_fudo_decidir('[{"local":"YA! PARAGUAY","fudo_id":"zz-102"},{"local":"YA! IRIGOYEN","fudo_id":"zz-102"}]',
                                  'vinculado', pg_temp.item('PV-0004'));
  insert into _r (caso, ok, detalle) select '5a vincular en 2 locales',
    v_n = 2 and count(*) = 2
    and bool_and(item_id = pg_temp.item('PV-0004') and decidido_por = '37794588-426a-4699-85df-889b6b828e07' and decidido_en is not null),
    v_n || ' cambiados'
  from fudo_catalogo where fudo_id = 'zz-102' and local in ('YA! PARAGUAY', 'YA! IRIGOYEN');
  insert into _r (caso, ok, detalle) select '5b el 102 de Córdoba sigue nuevo', estado = 'nuevo', estado
  from fudo_catalogo where local = 'YA! CORDOBA' and fudo_id = 'zz-102';

  -- 6. No se controla y deshacer
  v_n := nomenclador_fudo_decidir('[{"local":"YA! PARAGUAY","fudo_id":"zz-8"}]', 'no_controla');
  insert into _r (caso, ok, detalle) select '6a no se controla', estado = 'no_controla' and item_id is null, estado
  from fudo_catalogo where local = 'YA! PARAGUAY' and fudo_id = 'zz-8';
  v_n := nomenclador_fudo_decidir('[{"local":"YA! PARAGUAY","fudo_id":"zz-8"}]', 'nuevo');
  insert into _r (caso, ok, detalle) select '6b deshacer vuelve a nuevo', estado = 'nuevo' and decidido_por is null and decidido_en is null, estado
  from fudo_catalogo where local = 'YA! PARAGUAY' and fudo_id = 'zz-8';

  -- 7. Validaciones
  e := pg_temp.err($q$select nomenclador_fudo_decidir('[]', 'no_controla')$q$);
  insert into _r (caso, ok, detalle) values ('7a sin locales', e = 'Elegí al menos un local.', e);
  e := pg_temp.err($q$select nomenclador_fudo_decidir('[{"local":"YA! CORDOBA","fudo_id":"zz-102"}]', 'vinculado')$q$);
  insert into _r (caso, ok, detalle) values ('7b vincular sin ítem', e = 'Elegí el ítem del nomenclador.', e);
  e := pg_temp.err(format($q$select nomenclador_fudo_decidir('[{"local":"YA! CORDOBA","fudo_id":"zz-102"}]', 'no_controla', %L)$q$, pg_temp.item('PV-0004')));
  insert into _r (caso, ok, detalle) values ('7c no se controla con ítem', e = 'Solo se elige un ítem para vincular.', e);
  e := pg_temp.err(format($q$select nomenclador_fudo_decidir('[{"local":"YA! CORDOBA","fudo_id":"zz-102"}]', 'vinculado', %L)$q$,
       (select id from nomenclador_items where estado = 'archivado' limit 1)));
  insert into _r (caso, ok, detalle) values ('7d vincular a un ítem archivado', e like 'Ese ítem no existe o está archivado%', e);
  e := pg_temp.err(format($q$select nomenclador_fudo_decidir('[{"local":"YA! CORDOBA","fudo_id":"zz-102"},{"local":"YA! CORDOBA","fudo_id":"no-existe"}]', 'vinculado', %L)$q$, pg_temp.item('PT-0017')));
  insert into _r (caso, ok, detalle) values ('7e un producto que no existe frena todo', e like 'Algún producto ya no está%'
    and (select estado from fudo_catalogo where local = 'YA! CORDOBA' and fudo_id = 'zz-102') = 'nuevo', e);
  e := pg_temp.err($q$select nomenclador_fudo_decidir('[{"local":"YA! CORDOBA","fudo_id":"zz-102"}]', 'otro')$q$);
  insert into _r (caso, ok, detalle) values ('7f decisión inválida', e = 'Esa decisión no existe.', e);

  -- 8. Escritura directa y externos
  e := pg_temp.err($q$update fudo_catalogo set estado = 'no_controla' where local = 'YA! CORDOBA'$q$);
  insert into _r (caso, ok, detalle) values ('8a sin escritura directa', e like 'permission denied%', e);
  e := pg_temp.err($q$select nomenclador_guardar_externo(null, '{"sistema":"fudo","codigo":"zz-1","nombre":"x"}')$q$);
  insert into _r (caso, ok, detalle) values ('8b externos ya no acepta Fudo', e like 'Los productos de Fudo se vinculan desde%', e);
  e := pg_temp.err($q$select nomenclador_guardar_externo(null, '{"sistema":"posberry","codigo":"zz-posberry-1","nombre":"x"}')$q$);
  insert into _r (caso, ok, detalle) values ('8c Posberry sigue andando', e is null, e);
end $$;

-- 9. Sin el módulo
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$
declare e text;
begin
  insert into _r (caso, ok, detalle) select '9a no ve el catálogo', count(*) = 0, count(*)::text from fudo_catalogo;
  e := pg_temp.err($q$select nomenclador_fudo_decidir('[{"local":"YA! CORDOBA","fudo_id":"zz-102"}]', 'no_controla')$q$);
  insert into _r (caso, ok, detalle) values ('9b no puede decidir', e = 'No autorizado', e);
end $$;

select n, caso, ok, detalle from _r order by n;

rollback;
