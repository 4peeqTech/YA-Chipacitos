-- Revierte R1 (20261228120000): los gastos de Fudo vuelven a quedar sin proveedor, como antes.
-- Los pagos que ya se hicieron a nombre de un proveedor no se tocan.
begin;
select set_config('gastos.vincular_proveedor', 'on', true);
update public.gastos set proveedor_id = null where origen = 'fudo' and proveedor_id is not null;
drop trigger if exists gastos_fudo_proveedor on public.gastos;
drop function if exists public._gastos_fudo_proveedor();
drop function if exists public.gastos_fudo_proveedor_guardar(text, uuid, boolean);
drop function if exists public.gastos_fudo_proveedores_lista();
drop function if exists public._gastos_fudo_proveedores_aplicar(text);
drop function if exists public._gastos_fudo_pagado_a_otro(uuid, uuid);
drop table if exists public.gastos_fudo_proveedores;

create or replace function public._gastos_periodo_controlar()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  c_libres constant text[] := array['estado', 'fudo_sincronizado_en', 'fudo_estado', 'fudo_revisar', 'fudo_espera'];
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
    and abs(g.monto - p_monto) <= p_monto * 0.01
    and g.fecha between p_fecha - 15 and p_fecha + 15
    and not exists (select 1 from compras_facturas f where f.gasto_id = g.id)
  order by abs(g.monto - p_monto), abs(g.fecha - p_fecha)
  limit 5;
end;
$$;
commit;
