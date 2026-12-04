-- Escenarios del editor del checklist de Supervisión (migración 20261204100000).
--
-- Entra como distintas personas (rol authenticated + su JWT), llama a las
-- funciones supervision_checklist_* y anota si cada regla se cumple. Todo dentro
-- de begin … rollback: no cambia nada.
--
-- Uso (antepone la migración si todavía no está aplicada):
--   ESCENARIOS=docs/supervision/escenarios-checklist.sql scripts/permisos-editores-prueba.sh [migración.sql]
-- Resultado: una fila por caso con ok = true. Cualquier false es un error.

begin;

create temp table _caso (n serial, caso text, ok boolean, detalle text) on commit drop;
grant insert, select on _caso to authenticated;
grant usage on sequence _caso_n_seq to authenticated;

do $$
declare
  v_admin uuid := (select id from profiles where rol = 'admin' and estado = 'activo' order by nombre limit 1);
  v_super uuid := (select id from profiles where rol = 'supervisor_locales' and estado = 'activo' order by nombre limit 1);
  v_local uuid := (select id from profiles where rol = 'local' and estado = 'activo' order by nombre limit 1);
  v_bloque text;
  v_item text;
  v_item2 text;
  v_nuevo text;
  v_err text;
  v_ordenes int[];
  v_ids text[];
begin
  create or replace function pg_temp.como(p uuid) returns void language plpgsql as $f$
  begin
    perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
    perform set_config('request.jwt.claim.sub', p::text, true);
    execute 'set local role authenticated';
  end $f$;
  create or replace function pg_temp.yo() returns void language plpgsql as $f$
  begin
    execute 'reset role';
  end $f$;
  create or replace function pg_temp.caso(p_caso text, p_ok boolean, p_detalle text default null) returns void language sql as $f$
    insert into _caso (caso, ok, detalle) values (p_caso, coalesce(p_ok, false), p_detalle);
  $f$;

  perform pg_temp.caso('hay admin, supervisor de locales y cuenta de local para probar',
    v_admin is not null and v_super is not null and v_local is not null);

  -- 1. Admin: alta de sección y de pregunta.
  perform pg_temp.como(v_admin);
  v_bloque := supervision_checklist_guardar_bloque(null, '  Prueba sección ', 'Manual 1', array['sucursal', 'sucursal', 'fabrica']);
  perform pg_temp.caso('admin: alta de sección con ID nuevo, título sin espacios y tipos sin repetir',
    v_bloque like 's\_%' and exists (select 1 from supervision_bloques where id = v_bloque and titulo = 'Prueba sección'
      and tipos = array['fabrica', 'sucursal'] and activo
      and orden > (select max(orden) from supervision_bloques where id <> v_bloque and tipos && array['fabrica', 'sucursal'])),
    v_bloque);

  v_item := supervision_checklist_guardar_item(null, v_bloque, 'Pregunta uno', 'jugo', true);
  v_item2 := supervision_checklist_guardar_item(null, v_bloque, 'Pregunta dos', null, false);
  perform pg_temp.caso('admin: alta de preguntas al final de la sección',
    (select orden from supervision_items where id = v_item2) > (select orden from supervision_items where id = v_item)
      and exists (select 1 from supervision_items where id = v_item and condicion = 'jugo' and con_monto and activo));

  -- 2. Validaciones.
  begin
    perform supervision_checklist_guardar_item(null, v_bloque, '   ', null, false);
    perform pg_temp.caso('pregunta vacía se rechaza', false);
  exception when others then perform pg_temp.caso('pregunta vacía se rechaza', sqlerrm like '%texto%', sqlerrm); end;
  begin
    perform supervision_checklist_guardar_bloque(null, 'X', '', array[]::text[]);
    perform pg_temp.caso('sección sin tipo se rechaza', false);
  exception when others then perform pg_temp.caso('sección sin tipo se rechaza', sqlerrm like '%tipo%', sqlerrm); end;
  begin
    perform supervision_checklist_guardar_item(null, v_bloque, 'X', 'inventada', false);
    perform pg_temp.caso('condición desconocida se rechaza', false);
  exception when others then perform pg_temp.caso('condición desconocida se rechaza', true, sqlerrm); end;

  -- 3. Corregir redacción: mismo ID.
  perform supervision_checklist_guardar_item(v_item, v_bloque, 'Pregunta uno corregida', 'jugo', true, false);
  perform pg_temp.caso('corregir redacción conserva el ID',
    exists (select 1 from supervision_items where id = v_item and texto = 'Pregunta uno corregida' and activo));

  -- 4. Es otra pregunta: la vieja se desactiva, la nueva toma su lugar.
  v_nuevo := supervision_checklist_guardar_item(v_item, v_bloque, 'Otra cosa', null, false, true);
  perform pg_temp.caso('otra pregunta: ID nuevo en el mismo lugar y la vieja desactivada',
    v_nuevo <> v_item
      and exists (select 1 from supervision_items where id = v_item and not activo and texto = 'Pregunta uno corregida')
      and (select orden from supervision_items where id = v_nuevo) = (select orden from supervision_items where id = v_item),
    v_nuevo);

  -- 5. Otra pregunta conserva el parámetro (mx2_tiempo_max).
  v_nuevo := supervision_checklist_guardar_item('mx2', (select bloque_id from supervision_items where id = 'mx2'), 'Texto nuevo mx2', null, false, true);
  perform pg_temp.caso('otra pregunta conserva el parámetro de la vieja',
    (select parametro from supervision_items where id = v_nuevo) is not distinct from (select parametro from supervision_items where id = 'mx2'));

  -- 6. Ordenar: reparte los mismos valores de orden.
  select array_agg(orden order by orden), array_agg(id order by orden desc) into v_ordenes, v_ids
  from supervision_items where bloque_id = 'b1' and activo;
  perform supervision_checklist_ordenar('item', v_ids);
  perform pg_temp.caso('ordenar invierte la sección y usa los mismos valores',
    (select array_agg(id order by orden) from supervision_items where bloque_id = 'b1' and activo) = v_ids
      and (select array_agg(orden order by orden) from supervision_items where bloque_id = 'b1' and activo) = v_ordenes);

  update supervision_items set orden = 5 where id = any(v_ids[1:2]);
  perform supervision_checklist_ordenar('item', array[v_ids[2], v_ids[1]]);
  perform pg_temp.caso('ordenar separa órdenes repetidos',
    (select orden from supervision_items where id = v_ids[1]) > (select orden from supervision_items where id = v_ids[2]));

  -- 7. Cambiar de sección: va al final de la nueva.
  perform supervision_checklist_guardar_item(v_item2, 'b1', 'Pregunta dos', null, false, false);
  perform pg_temp.caso('cambiar de sección la manda al final',
    (select orden from supervision_items where id = v_item2) > (select max(orden) from supervision_items where bloque_id = 'b1' and id <> v_item2));

  -- 8. Desactivar y volver a activar.
  perform supervision_checklist_activar('bloque', v_bloque, false);
  perform supervision_checklist_activar('item', v_item2, false);
  perform pg_temp.caso('desactivar sección y pregunta',
    exists (select 1 from supervision_bloques where id = v_bloque and not activo)
      and exists (select 1 from supervision_items where id = v_item2 and not activo));
  perform supervision_checklist_activar('item', v_item2, true);
  perform pg_temp.caso('volver a activar',
    exists (select 1 from supervision_items where id = v_item2 and activo));

  -- 9. Supervisor de locales sin la acción: lee, no guarda.
  perform pg_temp.yo();
  delete from persona_permisos where persona_id = v_super and permiso = 'supervision.editar_listas';
  perform pg_temp.como(v_super);
  perform pg_temp.caso('supervisor sin la acción ve el checklist',
    (select count(*) from supervision_items) > 0);
  begin
    perform supervision_checklist_guardar_item(v_item2, 'b1', 'Hackeada', null, false, false);
    perform pg_temp.caso('supervisor sin la acción no guarda preguntas', false);
  exception when others then perform pg_temp.caso('supervisor sin la acción no guarda preguntas', sqlstate = '42501', sqlerrm); end;
  begin
    perform supervision_checklist_ordenar('bloque', array['b1', 'b2']);
    perform pg_temp.caso('supervisor sin la acción no ordena', false);
  exception when others then perform pg_temp.caso('supervisor sin la acción no ordena', sqlstate = '42501', sqlerrm); end;
  begin
    perform supervision_checklist_activar('item', 'p1', false);
    perform pg_temp.caso('supervisor sin la acción no desactiva', false);
  exception when others then perform pg_temp.caso('supervisor sin la acción no desactiva', sqlstate = '42501', sqlerrm); end;
  update supervision_items set texto = 'Directo' where id = 'p1';
  perform pg_temp.caso('supervisor sin la acción tampoco escribe directo en la tabla',
    (select texto from supervision_items where id = 'p1') <> 'Directo');

  -- 10. Supervisor con la acción (ajuste de persona): guarda.
  perform pg_temp.yo();
  insert into persona_permisos (persona_id, permiso, efecto) values (v_super, 'supervision.editar_listas', 'agregar')
  on conflict do nothing;
  perform pg_temp.como(v_super);
  perform pg_temp.caso('supervisor con la acción puede editar', puede_editar_listas_supervision());
  v_nuevo := supervision_checklist_guardar_item(null, 'b1', 'Del supervisor', null, false);
  perform pg_temp.caso('supervisor con la acción da de alta una pregunta',
    exists (select 1 from supervision_items where id = v_nuevo));

  -- 11. Cuenta de local: nada.
  perform pg_temp.yo();
  perform pg_temp.como(v_local);
  begin
    perform supervision_checklist_guardar_bloque(null, 'Local', '', array['sucursal']);
    perform pg_temp.caso('cuenta de local no crea secciones', false);
  exception when others then perform pg_temp.caso('cuenta de local no crea secciones', sqlstate = '42501', sqlerrm); end;

  perform pg_temp.yo();
end $$;

select n, caso, ok, detalle from _caso order by n;

rollback;
