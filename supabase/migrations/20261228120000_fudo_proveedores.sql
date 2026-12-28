-- R1 (reunión con Ceci, 23-12): cada nombre de proveedor que viene de Fudo se vincula una sola vez con un
-- proveedor del sistema, o se marca «no es un proveedor» (Cadetería interna, Logística…).
--
-- Hasta hoy ningún gasto de Fudo tenía proveedor_id (el nombre queda como texto en fudo_proveedor), y por eso
-- no se podían pagar juntas dos facturas de Montecarlo. La regla del pago no se toca: se completa el dato.
--
-- - Guardar un vínculo completa proveedor_id en los gastos que ya están, también en los de meses cerrados: es
--   lo único que cambia. No toca importes, fechas, cuentas, estados ni pagos.
-- - Los que lleguen lo toman solos (trigger), así que gastos_fudo_aplicar no cambia. _gastos_fudo_sin_cambios
--   tampoco: guardar un vínculo ya actualiza todos los gastos, no hace falta que la sincronización los repase.
-- - Un gasto pagado en la app a nombre de un proveedor no cambia de proveedor.
--
-- Reversión: docs/gastos/down/20261228120000_fudo_proveedores.sql.
-- Escenarios: docs/gastos/escenarios-fudo-proveedores.sql.

create table if not exists public.gastos_fudo_proveedores (
  -- El nombre de Fudo normalizado (_gastos_fudo_etiqueta).
  etiqueta         text primary key,
  -- Como se ve en Fudo, para mostrar.
  texto            text not null,
  -- Si se elimina el proveedor (solo se puede si no tiene gastos), el nombre vuelve a «sin vincular».
  proveedor_id     uuid references public.proveedores(id) on delete cascade,
  no_es_proveedor  boolean not null default false,
  actualizado_por  uuid references public.profiles(id) on delete set null,
  updated_at       timestamptz not null default now(),
  constraint gastos_fudo_proveedores_uno check ((proveedor_id is not null) <> no_es_proveedor)
);

alter table public.gastos_fudo_proveedores enable row level security;
drop policy if exists gastos_fudo_proveedores_clasificar_lee on public.gastos_fudo_proveedores;
create policy gastos_fudo_proveedores_clasificar_lee on public.gastos_fudo_proveedores
  for select to authenticated using ((select _gastos_clasificar()));
drop policy if exists gastos_ver_lee on public.gastos_fudo_proveedores;
create policy gastos_ver_lee on public.gastos_fudo_proveedores
  for select to authenticated using ((select _gastos_ver()));

-- ----------------------------------------------------------------------------
-- El proveedor de un gasto de Fudo, según su nombre en Fudo.
-- ----------------------------------------------------------------------------

-- ¿Se pagó en la app a nombre de otro proveedor? Entonces el gasto queda como está.
create or replace function public._gastos_fudo_pagado_a_otro(p_gasto_id uuid, p_proveedor_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from gastos_pagos a join pagos p on p.id = a.pago_id
    where a.gasto_id = p_gasto_id and p.anulado_en is null and p.origen = 'app'
      and p.proveedor_id is not null and p.proveedor_id is distinct from p_proveedor_id);
$$;
revoke all on function public._gastos_fudo_pagado_a_otro(uuid, uuid) from public, anon, authenticated;

create or replace function public._gastos_fudo_proveedor()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_prov uuid;
begin
  if new.origen is distinct from 'fudo'
     or (tg_op = 'UPDATE' and new.fudo_proveedor is not distinct from old.fudo_proveedor) then
    return new;
  end if;
  select v.proveedor_id into v_prov
    from gastos_fudo_proveedores v where v.etiqueta = _gastos_fudo_etiqueta(null, new.fudo_proveedor);
  if tg_op = 'UPDATE' and _gastos_fudo_pagado_a_otro(new.id, v_prov) then
    return new;
  end if;
  new.proveedor_id := v_prov;
  return new;
end;
$$;
revoke all on function public._gastos_fudo_proveedor() from public, anon, authenticated;

drop trigger if exists gastos_fudo_proveedor on public.gastos;
create trigger gastos_fudo_proveedor
  before insert or update of fudo_proveedor on public.gastos
  for each row execute function public._gastos_fudo_proveedor();

-- Meses cerrados: vincular el proveedor no cambia ningún número, así que se permite; todo lo demás sigue
-- bloqueado. Solo _gastos_fudo_proveedores_aplicar prende gastos.vincular_proveedor.
create or replace function public._gastos_periodo_controlar()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  c_libres text[] := array['estado', 'fudo_sincronizado_en', 'fudo_estado', 'fudo_revisar', 'fudo_espera'];
begin
  if tg_op = 'INSERT' then
    if not new.en_espera then
      perform _periodo_abierto(_gasto_periodo(new.periodo, new.fecha));
    end if;
    return new;
  elsif tg_op = 'DELETE' then
    if not old.en_espera then
      perform _periodo_abierto(_gasto_periodo(old.periodo, old.fecha));
    end if;
    return old;
  end if;

  if old.en_espera and new.en_espera then
    return new;
  end if;
  if coalesce(current_setting('gastos.vincular_proveedor', true), '') = 'on' then
    c_libres := c_libres || 'proveedor_id'::text;
  end if;
  if (to_jsonb(new) - c_libres) is not distinct from (to_jsonb(old) - c_libres)
     and (new.estado = 'Anulado') is not distinct from (old.estado = 'Anulado') then
    return new;
  end if;
  if not old.en_espera then
    perform _periodo_abierto(_gasto_periodo(old.periodo, old.fecha));
  end if;
  if not new.en_espera then
    perform _periodo_abierto(_gasto_periodo(new.periodo, new.fecha));
  end if;
  return new;
end $$;

-- Pone a los gastos de Fudo el proveedor de su vínculo (o se lo saca, si ya no tiene). Sin etiqueta, a todos:
-- lo usan esta migración y scripts/config-qa-a-prod.mjs. Devuelve cuántos cambiaron.
create or replace function public._gastos_fudo_proveedores_aplicar(p_etiqueta text default null)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_n integer;
begin
  perform set_config('gastos.vincular_proveedor', 'on', true);
  update gastos g
    set proveedor_id = x.proveedor_id
    from (
      select o.id, v.proveedor_id
      from gastos o
      left join gastos_fudo_proveedores v on v.etiqueta = _gastos_fudo_etiqueta(null, o.fudo_proveedor)
      where o.origen = 'fudo' and (p_etiqueta is null or _gastos_fudo_etiqueta(null, o.fudo_proveedor) = p_etiqueta)
    ) x
    where g.id = x.id and g.proveedor_id is distinct from x.proveedor_id
      and not _gastos_fudo_pagado_a_otro(g.id, x.proveedor_id);
  get diagnostics v_n = row_count;
  perform set_config('gastos.vincular_proveedor', '', true);
  return v_n;
end;
$$;
revoke all on function public._gastos_fudo_proveedores_aplicar(text) from public, anon, authenticated;
grant execute on function public._gastos_fudo_proveedores_aplicar(text) to service_role;

-- ----------------------------------------------------------------------------
-- Pantalla Clasificar Fudo › Proveedores.
-- ----------------------------------------------------------------------------
create or replace function public.gastos_fudo_proveedores_lista()
returns table (
  etiqueta text, texto text, locales text[], gastos bigint, impagos bigint, monto numeric,
  proveedor_id uuid, proveedor_nombre text, no_es_proveedor boolean, sugerido_id uuid, sugerido_nombre text
)
language sql
stable
security definer
set search_path = public
as $$
  select x.etiqueta, coalesce(v.texto, x.texto), x.locales, x.gastos, x.impagos, x.monto,
         v.proveedor_id, pr.nombre, coalesce(v.no_es_proveedor, false), s.id, s.nombre
  from (
    select _gastos_fudo_etiqueta(null, g.fudo_proveedor) as etiqueta,
           mode() within group (order by btrim(g.fudo_proveedor)) as texto,
           array_agg(distinct g.local order by g.local) as locales,
           count(*) as gastos,
           count(*) filter (where g.estado in ('Pendiente de pago', 'Parcial')) as impagos,
           sum(g.monto) as monto
    from gastos g
    where g.origen = 'fudo' and g.estado <> 'Anulado' and _gastos_clasificar()
    group by 1
  ) x
  left join gastos_fudo_proveedores v on v.etiqueta = x.etiqueta
  left join proveedores pr on pr.id = v.proveedor_id
  -- El que se llama igual, si es uno solo.
  left join lateral (
    select min(p.id::text)::uuid as id, min(p.nombre) as nombre
    from proveedores p
    where v.etiqueta is null and p.estado = 'activo' and _gastos_fudo_etiqueta(null, p.nombre) = x.etiqueta
    having count(*) = 1
  ) s on true
  where x.etiqueta is not null
  order by (v.etiqueta is null) desc, x.impagos desc, x.gastos desc, 2;
$$;
revoke execute on function public.gastos_fudo_proveedores_lista() from public, anon;
grant execute on function public.gastos_fudo_proveedores_lista() to authenticated;

-- Con proveedor: lo vincula. Con p_no_es_proveedor: lo marca. Sin ninguno: vuelve a «sin vincular».
-- Devuelve cuántos gastos cambiaron de proveedor.
create or replace function public.gastos_fudo_proveedor_guardar(
  p_texto text default null, p_proveedor_id uuid default null, p_no_es_proveedor boolean default false)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_etiqueta text := _gastos_fudo_etiqueta(null, p_texto);
  v_no       boolean := coalesce(p_no_es_proveedor, false);
begin
  if not _gastos_clasificar() then
    raise exception 'No tenés permiso para clasificar los gastos de Fudo.';
  end if;
  if v_etiqueta is null then
    raise exception 'Falta el nombre que viene de Fudo.';
  end if;
  if p_proveedor_id is not null and v_no then
    raise exception 'Elegí un proveedor o marcá que no es un proveedor, no las dos cosas.';
  end if;
  if p_proveedor_id is not null and not exists (select 1 from proveedores where id = p_proveedor_id and estado = 'activo') then
    raise exception 'Ese proveedor ya no está activo. Recargá la página y elegí otro.';
  end if;

  -- Espera a las sincronizaciones en curso: un gasto que esté entrando no se queda sin el vínculo.
  perform pg_advisory_xact_lock(hashtext('gastos_fudo:' || sucursal))
    from (select sucursal from locales_config where tiene_fudo order by sucursal) l;

  if p_proveedor_id is null and not v_no then
    delete from gastos_fudo_proveedores where etiqueta = v_etiqueta;
  else
    insert into gastos_fudo_proveedores (etiqueta, texto, proveedor_id, no_es_proveedor, actualizado_por)
    values (v_etiqueta, btrim(p_texto), p_proveedor_id, v_no, auth.uid())
    on conflict (etiqueta) do update
      set proveedor_id = excluded.proveedor_id, no_es_proveedor = excluded.no_es_proveedor,
          actualizado_por = excluded.actualizado_por, updated_at = now();
  end if;
  return _gastos_fudo_proveedores_aplicar(v_etiqueta);
end;
$$;
revoke execute on function public.gastos_fudo_proveedor_guardar(text, uuid, boolean) from public, anon;
grant execute on function public.gastos_fudo_proveedor_guardar(text, uuid, boolean) to authenticated;

-- ----------------------------------------------------------------------------
-- Compras sigue igual: al cargar una factura no propone gastos de Fudo (antes no aparecían porque no tenían
-- proveedor). Los corrige la sincronización, no la factura.
-- ----------------------------------------------------------------------------
create or replace function public.compras_buscar_gasto_candidato(
  p_proveedor_id uuid default null, p_monto numeric default null, p_fecha date default null)
returns table (id uuid, fecha date, monto numeric, estado text, local text, categoria text, observaciones text)
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  if not tiene_permiso('compras.facturas') then
    raise exception 'Solo un administrador puede ver los gastos.';
  end if;
  if p_proveedor_id is null or p_monto is null or p_monto <= 0 or p_fecha is null then
    return;
  end if;

  return query
  select g.id, g.fecha, g.monto, g.estado, g.local, g.categoria, g.observaciones
  from gastos g
  where g.proveedor_id = p_proveedor_id
    and g.origen <> 'fudo'
    and abs(g.monto - p_monto) <= p_monto * 0.01
    and g.fecha between p_fecha - 15 and p_fecha + 15
    and not exists (select 1 from compras_facturas f where f.gasto_id = g.id)
  order by abs(g.monto - p_monto), abs(g.fecha - p_fecha)
  limit 5;
end;
$$;

-- ----------------------------------------------------------------------------
-- Lo que ya se sabe: los que se llaman igual que un proveedor quedan vinculados, y los tres que no son
-- proveedores, marcados. En producción todavía no hay gastos de Fudo: ahí los vínculos los copia T11.
-- ----------------------------------------------------------------------------
insert into public.gastos_fudo_proveedores (etiqueta, texto, proveedor_id)
select f.etiqueta, f.texto, min(p.id::text)::uuid
from (
  select public._gastos_fudo_etiqueta(null, fudo_proveedor) as etiqueta, mode() within group (order by btrim(fudo_proveedor)) as texto
  from public.gastos where origen = 'fudo' group by 1
) f
join public.proveedores p on p.estado = 'activo' and public._gastos_fudo_etiqueta(null, p.nombre) = f.etiqueta
group by 1, 2
having count(*) = 1
on conflict (etiqueta) do nothing;

insert into public.gastos_fudo_proveedores (etiqueta, texto, no_es_proveedor)
select public._gastos_fudo_etiqueta(null, fudo_proveedor), mode() within group (order by btrim(fudo_proveedor)), true
from public.gastos
where origen = 'fudo' and public._gastos_fudo_etiqueta(null, fudo_proveedor) in ('cadeteria interna', 'logistica', 'cubre franco')
group by 1
on conflict (etiqueta) do nothing;

select public._gastos_fudo_proveedores_aplicar();
