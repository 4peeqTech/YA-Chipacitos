-- Nomenclador v2 · T3: la sugerencia también propone «No se controla».
--
-- Si el mismo producto (mismo nombre, o el mismo sin "(- N% DESCUENTO)" ni
-- "P YA ") ya se marcó «No se controla» en otro local, se sugiere lo mismo.
-- Así los cafés, bebidas y combos que San Lorenzo ya tiene decididos salen
-- resueltos para los demás locales.
--
-- Cambia lo que devuelve nomenclador_fudo_sugerencias (agrega estado), así
-- que se borra y se vuelve a crear.
-- Down: docs/nomenclador/down/20261204200000_nomenclador_fudo_sugerir_no_controla.sql

drop function if exists public.nomenclador_fudo_sugerencias();

-- Para cada producto nuevo, la decisión que probablemente corresponde:
--   1. el mismo nombre ya decidido en otro local (o con otro ID);
--   2. si no, el mismo nombre sin "(- N% DESCUENTO)" ni "P YA ".
-- Entre varios candidatos gana el mismo ID, después vincular sobre «No se
-- controla», después el producto sin descuento y después el ítem más usado.
-- Cada nombre se normaliza una sola vez (con ~1000 productos, normalizar
-- dentro del cruce tardaba 12 s y la consulta de la página se cortaba).
create function public.nomenclador_fudo_sugerencias()
returns table (local text, fudo_id text, estado text, item_id uuid, motivo text)
language sql stable security invoker set search_path = public as $$
  with todos as (
    select c.local, c.fudo_id, c.nombre, c.estado, c.item_id,
           _fudo_normalizar(c.nombre) as norm, _fudo_nombre_base(c.nombre) as base
    from fudo_catalogo c
  ),
  decididos as (
    select t.*, count(*) over (partition by t.estado, t.item_id) as usos
    from todos t
    left join nomenclador_items i on i.id = t.item_id
    where (t.estado = 'vinculado' and i.estado = 'activo') or t.estado = 'no_controla'
  ),
  candidatos as (
    select n.local, n.fudo_id, d.estado, d.item_id,
           d.norm = n.norm as mismo_nombre, d.fudo_id = n.fudo_id as mismo_id,
           d.norm = d.base as sin_descuento, d.usos,
           d.local as d_local, d.fudo_id as d_fudo_id, d.nombre as d_nombre
    from todos n
    join decididos d
      on (d.norm = n.norm or d.base = n.base)
     and (d.local, d.fudo_id) <> (n.local, n.fudo_id)
    where n.estado = 'nuevo'
  )
  select distinct on (c.local, c.fudo_id)
         c.local, c.fudo_id, c.estado, c.item_id,
         case
           when c.mismo_nombre and c.estado = 'vinculado'
             then 'Mismo nombre, vinculado en ' || c.d_local || ' (ID ' || c.d_fudo_id || ')'
           when c.mismo_nombre
             then 'En ' || c.d_local || ' no se controla'
           when c.estado = 'vinculado'
             then 'Como «' || c.d_nombre || '» en ' || c.d_local
           else 'Como «' || c.d_nombre || '», que en ' || c.d_local || ' no se controla'
         end
  from candidatos c
  order by c.local, c.fudo_id, c.mismo_nombre desc, c.mismo_id desc, (c.estado = 'vinculado') desc,
           c.sin_descuento desc, c.usos desc, c.d_local, c.d_fudo_id;
$$;

revoke execute on function public.nomenclador_fudo_sugerencias() from public, anon;
grant execute on function public.nomenclador_fudo_sugerencias() to authenticated, service_role;
