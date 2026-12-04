-- Escenarios de Nomenclador v2 · T4 (Compras apunta al nomenclador): alta
-- con y sin ítem, tipo por categoría, reuso por nombre, varios insumos en un
-- ítem, validaciones, historial y los chequeos del lado del nomenclador.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/nomenclador/escenarios-compras.sql
--
-- Para probar antes de aplicar la migración: armar un archivo con "begin;",
-- el contenido de 20261204220000_compras_nomenclador_vinculo.sql y este
-- archivo sin su "begin;".
--
-- Usuarios de dev:
--   qa-admin        37794588-426a-4699-85df-889b6b828e07
--   qa-coordinador  01e4dfd9-598f-49ac-87fd-15c538cc0ed9 (Compras, sin el nomenclador)
--   qa-local        93b4b0a1-a7c2-4932-a17e-9be77de9dc60 (sin Compras)
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
create temp table _ids (clave text primary key, id uuid);
grant all on _r, _ids to authenticated;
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

-- Datos que se usan (como dueño de la base, antes de cambiar de rol).
insert into _ids values
  ('prov',     (select id from proveedores where estado = 'activo' order by nombre limit 1)),
  ('cat_mp',   (select id from compras_categorias where tipo_nomenclador = 'materia_prima' limit 1)),
  ('huevo',    (select id from nomenclador_items where codigo = 'MP-0020')),
  ('fecula',   (select id from nomenclador_items where codigo = 'MP-0019')),
  ('pt',       (select id from nomenclador_items where tipo = 'producto_terminado' and estado = 'activo' limit 1)),
  ('archivado',(select id from nomenclador_items where estado = 'archivado' and tipo in ('materia_prima', 'insumo') limit 1));

create function pg_temp.id(p text) returns uuid language sql as $$ select id from _ids where clave = p $$;
create function pg_temp.prov() returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('proveedor_id', pg_temp.id('prov'), 'es_principal', true, 'activo', true))
$$;

select pg_temp.como('01e4dfd9-598f-49ac-87fd-15c538cc0ed9');

do $$
declare
  r jsonb; e text; v_item uuid; v_nom uuid;
begin
  -- 0. Precondición: Compras sí, nomenclador no
  insert into _r (caso, ok, detalle) values ('0 coordinador: Compras sí, nomenclador no',
    tiene_acceso_compras() and not tiene_acceso_nomenclador(), null);

  -- 1. Alta sin ítem, categoría Materia prima → crea MP «a revisar»
  r := compras_guardar_insumo(null, jsonb_build_object('nombre', 'zz Insumo T4 nuevo', 'unidad', 'Bolsa',
         'unidad_base', 'kg', 'categoria_id', pg_temp.id('cat_mp')), pg_temp.prov());
  v_item := (r->>'item_id')::uuid;
  select nomenclador_item_id into v_nom from compras_items where id = v_item;
  insert into _ids values ('item1', v_item), ('nom1', v_nom);
  -- Se lee con compras_opciones_nomenclador: es lo que ve quien compra (sin RLS del nomenclador).
  insert into _r (caso, ok, detalle) select '1 alta sin ítem crea MP a revisar',
    coalesce(bool_and(i.tipo = 'materia_prima' and i.a_revisar and i.nombre = 'zz Insumo T4 nuevo' and i.unidad_base = 'kg' and i.codigo like 'MP-%'), false),
    string_agg(i.codigo || ' ' || i.tipo, ', ')
  from compras_opciones_nomenclador() i where i.id = v_nom;

  -- 2. Sin categoría → insumo
  r := compras_guardar_insumo(null, '{"nombre":"zz bolsa T4","unidad":"Paquete","unidad_base":"unidades"}', pg_temp.prov());
  insert into _r (caso, ok, detalle) select '2 sin categoría → insumo', coalesce(bool_and(i.tipo = 'insumo'), false), string_agg(i.codigo, ', ')
  from compras_items c join compras_opciones_nomenclador() i on i.id = c.nomenclador_item_id where c.id = (r->>'item_id')::uuid;

  -- 3. Con ítem existente, y dos insumos en el mismo ítem
  r := compras_guardar_insumo(null, jsonb_build_object('nombre', 'zz huevos T4 a', 'unidad', 'Cajón', 'unidad_base', 'unidades',
         'nomenclador_item_id', pg_temp.id('huevo')), pg_temp.prov());
  r := compras_guardar_insumo(null, jsonb_build_object('nombre', 'zz huevos T4 b', 'unidad', 'Maple', 'unidad_base', 'unidades',
         'nomenclador_item_id', pg_temp.id('huevo')), pg_temp.prov());
  insert into _r (caso, ok, detalle) select '3 dos insumos en el mismo ítem', count(*) = 2, count(*)::text
  from compras_items where nomenclador_item_id = pg_temp.id('huevo') and nombre like 'zz huevos T4%';

  -- 4. Nombre que ya es un alternativo de un ítem → lo reusa
  r := compras_guardar_insumo(null, '{"nombre":"FÉCULAS","unidad":"Bolsa","unidad_base":"kg"}', pg_temp.prov());
  insert into _r (caso, ok, detalle) select '4 reusa por nombre alternativo (FÉCULAS → MP-0019)',
    nomenclador_item_id = pg_temp.id('fecula'), null
  from compras_items where id = (r->>'item_id')::uuid;

  -- 5. Validaciones
  e := pg_temp.err(format($q$select compras_guardar_insumo(null, %L, %L)$q$,
       jsonb_build_object('nombre', 'zz pt T4', 'unidad', 'u', 'unidad_base', 'unidades', 'nomenclador_item_id', pg_temp.id('pt')), pg_temp.prov()));
  insert into _r (caso, ok, detalle) values ('5a no acepta un producto terminado', e like 'Ese ítem del nomenclador no sirve para Compras%', e);
  e := pg_temp.err(format($q$select compras_guardar_insumo(null, %L, %L)$q$,
       jsonb_build_object('nombre', 'zz arch T4', 'unidad', 'u', 'unidad_base', 'unidades', 'nomenclador_item_id', pg_temp.id('archivado')), pg_temp.prov()));
  insert into _r (caso, ok, detalle) values ('5b no acepta un ítem archivado', e like 'Ese ítem del nomenclador no sirve para Compras%', e);
  e := pg_temp.err($q$select _nomenclador_crear_desde_compras('zz directo')$q$);
  insert into _r (caso, ok, detalle) values ('5c el helper no se llama directo', e like 'permission denied%', e);

  -- 6. Edición: cambiar el ítem queda en el historial
  r := compras_guardar_insumo(pg_temp.id('item1'), jsonb_build_object('nomenclador_item_id', pg_temp.id('fecula')));
  insert into _r (caso, ok, detalle) select '6a cambiar el ítem', c.nomenclador_item_id = pg_temp.id('fecula')
    and exists (select 1 from compras_items_historial h where h.item_id = c.id and h.campo = 'nomenclador'
                 and h.valor_nuevo like 'MP-0019 %'),
    (select valor_anterior || ' → ' || valor_nuevo from compras_items_historial h where h.item_id = c.id and h.campo = 'nomenclador' limit 1)
  from compras_items c where c.id = pg_temp.id('item1');
  -- null = crear uno nuevo con el nombre del insumo (reusa el que creó el caso 1)
  r := compras_guardar_insumo(pg_temp.id('item1'), '{"nomenclador_item_id":null}');
  insert into _r (caso, ok, detalle) select '6b null crea (o reusa) por nombre', nomenclador_item_id = pg_temp.id('nom1'), null
  from compras_items where id = pg_temp.id('item1');
  -- editar otra cosa no toca el vínculo
  r := compras_guardar_insumo(pg_temp.id('item1'), '{"stock_minimo":3}');
  insert into _r (caso, ok, detalle) select '6c editar otro campo no toca el vínculo', nomenclador_item_id = pg_temp.id('nom1'), null
  from compras_items where id = pg_temp.id('item1');

  -- 7. Opciones para elegir desde Compras
  insert into _r (caso, ok, detalle) select '7a opciones: solo MP e insumos activos',
    count(*) > 0 and bool_and(tipo in ('materia_prima', 'insumo')), count(*)::text
  from compras_opciones_nomenclador();
end $$;

-- 8. Del lado del nomenclador (admin)
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
do $$
declare e text;
begin
  e := pg_temp.err(format('select nomenclador_archivar_item(%L, true)', pg_temp.id('huevo')));
  insert into _r (caso, ok, detalle) values ('8a no se archiva un ítem que usa Compras', e like 'No se puede archivar: Compras lo usa%', e);
  e := pg_temp.err(format('select nomenclador_guardar_item(%L, %L)', pg_temp.id('nom1'), '{"tipo":"producto_terminado"}'));
  insert into _r (caso, ok, detalle) values ('8b no cambia a otro tipo si lo usa Compras', e like 'Compras lo usa como materia prima o insumo%', e);
  e := pg_temp.err(format('select nomenclador_guardar_item(%L, %L)', pg_temp.id('nom1'), '{"tipo":"insumo"}'));
  insert into _r (caso, ok, detalle) values ('8c sí puede pasar de materia prima a insumo', e is null, e);
end $$;

-- 9. Sin Compras
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$
declare e text;
begin
  e := pg_temp.err('select count(*) from compras_opciones_nomenclador()');
  insert into _r (caso, ok, detalle) values ('9 opciones sin Compras', e = 'No autorizado', e);
end $$;

select n, caso, ok, detalle from _r order by n;

rollback;
