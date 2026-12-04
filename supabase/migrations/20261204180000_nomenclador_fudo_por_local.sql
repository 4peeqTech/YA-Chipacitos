-- Nomenclador v2 · T1: Fudo por local.
-- Plan: artifact de Traycer "Nomenclador v2: plan técnico" (épica nomenclador-v2).
--
-- En Fudo cada local es una cuenta propia y el mismo ID de producto es otro
-- producto según el local (el 102 es "Kg. CHEDDAR CONG." en Córdoba y
-- "Kg. CHEDDAR HORNEADOS" en Paraguay). Por eso el vínculo deja de ser
-- (sistema, código) y pasa a ser local + producto de Fudo → ítem, con una
-- decisión explícita por producto: vinculado, no se controla o nuevo.
--
--   1. Normalizar nombres de Fudo (para agrupar y sugerir)
--   2. fudo_catalogo y fudo_catalogo_locales
--   3. Mudanza de los códigos de Fudo de nomenclador_externos a San Lorenzo
--      (de donde se cargaron); externos queda solo para Posberry
--   4. RLS: solo lectura; escriben las RPCs y la sincronización (service role)
--   5. RPCs: nomenclador_fudo_decidir, nomenclador_fudo_sugerencias
--
-- Down: docs/nomenclador/down/20261204180000_nomenclador_fudo_por_local.sql


-- ---------------------------------------------------------------------------
-- 1. Normalizar nombres
-- ---------------------------------------------------------------------------

-- Minúsculas, sin tildes y con un solo espacio entre palabras.
create or replace function public._fudo_normalizar(p text)
returns text language sql immutable set search_path = public as $$
  select nullif(regexp_replace(
    lower(translate(btrim(coalesce(p, '')), 'ÁÉÍÓÚÜÑáéíóúüñ', 'AEIOUUNaeiouun')),
    '\s+', ' ', 'g'), '');
$$;

-- Nombre base: sin "(- 10% DESCUENTO)" / "(-20% DESCUENTO)" ni el prefijo
-- "P YA " de los pedidos. Sirve para sugerir el mismo ítem que la versión
-- sin descuento.
create or replace function public._fudo_nombre_base(p text)
returns text language sql immutable set search_path = public as $$
  select nullif(btrim(regexp_replace(regexp_replace(regexp_replace(
    _fudo_normalizar(p),
    '\(\s*-?\s*\d+\s*%\s*(de )?descuento\s*\)', '', 'g'),
    '^p ya\s+', ''),
    '\s+', ' ', 'g')), '');
$$;


-- ---------------------------------------------------------------------------
-- 2. Tablas
-- ---------------------------------------------------------------------------

create table public.fudo_catalogo (
  local            text not null references public.locales_config(sucursal) on update cascade on delete cascade,
  fudo_id          text not null check (btrim(fudo_id) <> ''),
  nombre           text not null,                 -- como está hoy en Fudo
  nombre_anterior  text,                          -- si cambió en Fudo; se limpia al decidir
  categoria_fudo   text,
  en_fudo          boolean not null default true, -- false si dejó de venir en el catálogo
  estado           text not null default 'nuevo' check (estado in ('nuevo', 'vinculado', 'no_controla')),
  item_id          uuid references public.nomenclador_items(id) on delete restrict,
  decidido_por     uuid references public.profiles(id) on delete set null,
  decidido_en      timestamptz,
  primera_vez      timestamptz not null default now(),
  ultima_vez       timestamptz not null default now(),   -- última vez que vino en el catálogo
  primary key (local, fudo_id),
  constraint fudo_catalogo_vinculo check ((estado = 'vinculado') = (item_id is not null))
);
create index fudo_catalogo_item_idx on public.fudo_catalogo (item_id) where item_id is not null;
create index fudo_catalogo_nuevos_idx on public.fudo_catalogo (local) where estado = 'nuevo';

comment on table public.fudo_catalogo is
  'Catálogo de productos de Fudo por local y la decisión sobre cada uno (vinculado a un ítem del nomenclador, no se controla o nuevo). Lo llena la sincronización; lo deciden las RPCs nomenclador_fudo_*.';

-- Estado de la última vez que se trajo el catálogo de cada local.
create table public.fudo_catalogo_locales (
  local           text primary key references public.locales_config(sucursal) on update cascade on delete cascade,
  ultimo_intento  timestamptz,
  ultima_ok       timestamptz,
  ultimo_error    text,                   -- texto para mostrar; null si la última vez anduvo
  productos       integer,
  pendiente       boolean not null default false   -- quedó a medias (tiempo del cron); se retoma
);


-- ---------------------------------------------------------------------------
-- 3. Mudanza de los códigos de Fudo
-- ---------------------------------------------------------------------------
-- Los 120 códigos de Fudo del nomenclador se cargaron mirando San Lorenzo
-- (115 coinciden con su catálogo). Pasan a ese local:
--   - con ítem activo   → vinculado
--   - con ítem archivado → no se controla (Marcos archivó cafés, combos, etc.:
--     ya decidió no seguirlos)
--   - sin ítem          → nuevo
-- La primera sincronización (T2) corrige los nombres y trae los demás locales.

do $$
declare
  v_fudo int;
begin
  select count(*) into v_fudo from nomenclador_externos where sistema = 'fudo';
  if v_fudo > 0 and not exists (select 1 from locales_config where sucursal = 'YA! SAN LORENZO') then
    raise exception 'Hay % códigos de Fudo para mudar y no existe el local YA! SAN LORENZO.', v_fudo;
  end if;

  insert into fudo_catalogo (local, fudo_id, nombre, estado, item_id, decidido_en, primera_vez, ultima_vez)
  select 'YA! SAN LORENZO', btrim(e.codigo), e.nombre,
         case when i.estado = 'activo' then 'vinculado'
              when i.estado = 'archivado' then 'no_controla'
              else 'nuevo' end,
         case when i.estado = 'activo' then e.item_id end,
         case when i.id is not null then e.updated_at end,
         e.created_at, e.created_at
  from nomenclador_externos e
  left join nomenclador_items i on i.id = e.item_id
  where e.sistema = 'fudo';

  delete from nomenclador_externos where sistema = 'fudo';
end $$;

alter table public.nomenclador_externos drop constraint nomenclador_externos_sistema_check;
alter table public.nomenclador_externos add constraint nomenclador_externos_sistema_check check (sistema = 'posberry');
alter table public.nomenclador_externos alter column sistema set default 'posberry';

-- nomenclador_guardar_externo: ahora solo Posberry.
create or replace function public.nomenclador_guardar_externo(p_externo_id uuid default null, p_datos jsonb default '{}'::jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_id uuid := p_externo_id;
  v_constraint text;
begin
  if not tiene_acceso_nomenclador() then raise exception 'No autorizado'; end if;
  if jsonb_typeof(p_datos) <> 'object' then raise exception 'Los datos del código no son válidos.'; end if;
  begin
    if v_id is null then
      if coalesce(btrim(p_datos->>'codigo'), '') = '' then raise exception 'El código es obligatorio.'; end if;
      if coalesce(p_datos->>'sistema', 'posberry') <> 'posberry' then
        raise exception 'Los productos de Fudo se vinculan desde la pestaña Fudo, por local.';
      end if;
      insert into nomenclador_externos (sistema, codigo, nombre, item_id, origen, activo, notas)
      values ('posberry', btrim(p_datos->>'codigo'), coalesce(btrim(p_datos->>'nombre'), ''),
              (p_datos->>'item_id')::uuid, 'manual', coalesce((p_datos->>'activo')::boolean, true),
              nullif(btrim(p_datos->>'notas'), ''))
      returning id into v_id;
    else
      update nomenclador_externos set
        nombre     = case when p_datos ? 'nombre' then coalesce(btrim(p_datos->>'nombre'), '') else nombre end,
        item_id    = case when p_datos ? 'item_id' then (p_datos->>'item_id')::uuid else item_id end,
        activo     = case when p_datos ? 'activo' then (p_datos->>'activo')::boolean else activo end,
        notas      = case when p_datos ? 'notas' then nullif(btrim(p_datos->>'notas'), '') else notas end,
        updated_at = now()
      where id = v_id;
      if not found then raise exception 'Ese código no existe. Recargá la página.'; end if;
    end if;
  exception
    when unique_violation or check_violation then
      get stacked diagnostics v_constraint = constraint_name;
      raise exception '%', _nomenclador_mensaje_constraint(v_constraint);
    when foreign_key_violation then
      raise exception 'Ese ítem ya no existe. Recargá la página.';
  end;
  return v_id;
end $$;


-- ---------------------------------------------------------------------------
-- 4. RLS
-- ---------------------------------------------------------------------------

alter table public.fudo_catalogo         enable row level security;
alter table public.fudo_catalogo_locales enable row level security;

create policy fudo_catalogo_lectura on public.fudo_catalogo
  for select to authenticated using ((select tiene_acceso_nomenclador()));
create policy fudo_catalogo_locales_lectura on public.fudo_catalogo_locales
  for select to authenticated using ((select tiene_acceso_nomenclador()));

revoke insert, update, delete, truncate on public.fudo_catalogo, public.fudo_catalogo_locales from anon, authenticated;
grant select on public.fudo_catalogo, public.fudo_catalogo_locales to authenticated;
grant select, insert, update, delete on public.fudo_catalogo, public.fudo_catalogo_locales to service_role;


-- ---------------------------------------------------------------------------
-- 5. RPCs
-- ---------------------------------------------------------------------------

-- Decide sobre varios productos de Fudo de una vez (una fila de la pantalla
-- agrupa el mismo ID y nombre en varios locales).
--   p_filas:  [{"local": "YA! PARAGUAY", "fudo_id": "102"}, ...]
--   p_estado: 'vinculado' (con p_item_id) | 'no_controla' | 'nuevo' (deshacer)
-- Devuelve cuántos productos cambió.
create or replace function public.nomenclador_fudo_decidir(p_filas jsonb, p_estado text, p_item_id uuid default null)
returns integer language plpgsql security definer set search_path = public as $$
declare
  v_pedidos int;
  v_cambiados int;
begin
  if not tiene_acceso_nomenclador() then raise exception 'No autorizado'; end if;
  if jsonb_typeof(p_filas) <> 'array' or jsonb_array_length(p_filas) = 0 then
    raise exception 'Elegí al menos un local.';
  end if;
  if p_estado not in ('vinculado', 'no_controla', 'nuevo') then
    raise exception 'Esa decisión no existe.';
  end if;
  if p_estado = 'vinculado' then
    if p_item_id is null then raise exception 'Elegí el ítem del nomenclador.'; end if;
    if not exists (select 1 from nomenclador_items where id = p_item_id and estado = 'activo') then
      raise exception 'Ese ítem no existe o está archivado. Recargá la página.';
    end if;
  elsif p_item_id is not null then
    raise exception 'Solo se elige un ítem para vincular.';
  end if;

  select count(distinct (f->>'local', f->>'fudo_id')) into v_pedidos
  from jsonb_array_elements(p_filas) f;

  update fudo_catalogo c set
    estado          = p_estado,
    item_id         = case when p_estado = 'vinculado' then p_item_id end,
    decidido_por    = case when p_estado = 'nuevo' then null else auth.uid() end,
    decidido_en     = case when p_estado = 'nuevo' then null else now() end,
    nombre_anterior = null
  where (c.local, c.fudo_id) in (
    select f->>'local', f->>'fudo_id' from jsonb_array_elements(p_filas) f
  );
  get diagnostics v_cambiados = row_count;

  if v_cambiados <> v_pedidos then
    raise exception 'Algún producto ya no está en el catálogo. Recargá la página.';
  end if;
  return v_cambiados;
end $$;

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

revoke execute on function public._fudo_normalizar(text) from public, anon;
revoke execute on function public._fudo_nombre_base(text) from public, anon;
revoke execute on function public.nomenclador_fudo_decidir(jsonb, text, uuid) from public, anon;
revoke execute on function public.nomenclador_fudo_sugerencias() from public, anon;
grant execute on function public._fudo_normalizar(text) to authenticated, service_role;
grant execute on function public._fudo_nombre_base(text) to authenticated, service_role;
grant execute on function public.nomenclador_fudo_decidir(jsonb, text, uuid) to authenticated;
grant execute on function public.nomenclador_fudo_sugerencias() to authenticated, service_role;
