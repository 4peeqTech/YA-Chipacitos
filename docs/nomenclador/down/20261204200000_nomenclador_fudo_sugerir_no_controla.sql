-- Down de 20261204200000_nomenclador_fudo_sugerir_no_controla: vuelve a la
-- sugerencia de T1 (solo vincular, sin «No se controla»).
begin;
drop function if exists public.nomenclador_fudo_sugerencias();
-- Para cada producto nuevo, el ítem que probablemente corresponde:
--   1. el mismo nombre ya vinculado en otro local (o con otro ID);
--   2. si no, el mismo nombre sin "(- N% DESCUENTO)" ni "P YA ".
-- Entre varios candidatos gana el mismo ID, después el producto sin descuento
-- y después el ítem más usado.
create or replace function public.nomenclador_fudo_sugerencias()
returns table (local text, fudo_id text, item_id uuid, motivo text)
language sql stable security invoker set search_path = public as $$
  with vinculados as (
    select c.local, c.fudo_id, c.nombre, c.item_id,
           _fudo_normalizar(c.nombre) as norm, _fudo_nombre_base(c.nombre) as base,
           count(*) over (partition by c.item_id) as usos
    from fudo_catalogo c
    join nomenclador_items i on i.id = c.item_id and i.estado = 'activo'
    where c.estado = 'vinculado'
  )
  select n.local, n.fudo_id, s.item_id, s.motivo
  from fudo_catalogo n
  cross join lateral (
    select v.item_id,
           case when v.norm = _fudo_normalizar(n.nombre)
                then 'Mismo nombre, vinculado en ' || v.local || ' (ID ' || v.fudo_id || ')'
                else 'Como «' || v.nombre || '» en ' || v.local end as motivo
    from vinculados v
    where (v.local, v.fudo_id) <> (n.local, n.fudo_id)
      and (v.norm = _fudo_normalizar(n.nombre) or v.base = _fudo_nombre_base(n.nombre))
    order by (v.norm = _fudo_normalizar(n.nombre)) desc, (v.fudo_id = n.fudo_id) desc,
             (v.norm = v.base) desc, v.usos desc, v.local, v.fudo_id
    limit 1
  ) s
  where n.estado = 'nuevo';
$$;
revoke execute on function public.nomenclador_fudo_sugerencias() from public, anon;
grant execute on function public.nomenclador_fudo_sugerencias() to authenticated, service_role;
delete from supabase_migrations.schema_migrations where version = '20261204200000';
commit;
