-- T10 del plan de cierre de Gastos: doble control de la liquidación semanal.
-- Cada cliente «Suc. …» del mayorista queda vinculado a su local (clientes.local), sugerido
-- por nombre y editable en Tesorería › Clientes. La liquidación compara lo que el local cargó
-- en Fudo como compra a la fábrica con lo que la fábrica le facturó en Posberry esa semana.
-- Es un aviso: no bloquea nada.
-- Reversión: docs/gastos/down/20261222210000_liquidacion_control_posberry.sql

alter table public.clientes
  add column if not exists local text references public.locales_config(sucursal) on update cascade on delete set null;

comment on column public.clientes.local is
  'T10: el local de un cliente «Suc. …» del mayorista, para comparar la liquidación con Posberry.';

-- «Suc. La Unidad» → YA! UNIDAD, «Suc. Santa Fé» → YA! SANTA FE. Sin coincidencia, null.
create or replace function public._cliente_local_sugerido(p_nombre text)
 returns text
 language sql
 stable
 set search_path to 'public'
as $function$
  select l.sucursal from locales_config l
  where upper(translate(regexp_replace(l.sucursal, '^YA!\s*', '', 'i'), 'ÁÉÍÓÚÜáéíóúü', 'AEIOUUaeiouu'))
      = upper(translate(regexp_replace(regexp_replace(btrim(coalesce(p_nombre, '')), '^Suc\.?\s*', '', 'i'), '^La\s+', '', 'i'), 'ÁÉÍÓÚÜáéíóúü', 'AEIOUUaeiouu'))
  limit 1
$function$;

-- Los clientes sucursal nuevos que trae Posberry llegan con su local sugerido.
create or replace function public._clientes_local_sugerir()
 returns trigger
 language plpgsql
 set search_path to 'public'
as $function$
begin
  if new.es_sucursal and new.local is null and (tg_op = 'INSERT' or not old.es_sucursal) then
    new.local := _cliente_local_sugerido(new.nombre);
  end if;
  return new;
end $function$;

drop trigger if exists clientes_local_sugerir on public.clientes;
create trigger clientes_local_sugerir before insert or update of es_sucursal on public.clientes
  for each row execute function public._clientes_local_sugerir();

update public.clientes set local = _cliente_local_sugerido(nombre)
where es_sucursal and local is null;

-- Las facturas de Posberry de la semana de cada local vinculado. Un local vinculado sin
-- facturas viene con una fila sin factura (factura_id null): Posberry dice 0.
create or replace function public.liquidacion_posberry(p_desde date)
 returns table(local text, cliente text, factura_id uuid, tipo text, punto_venta integer, numero bigint, fecha date, total numeric, es_nc boolean)
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver la liquidación.';
  end if;
  if p_desde is null or extract(isodow from p_desde) <> 1 then
    raise exception 'La semana empieza un lunes.';
  end if;
  return query
  select c.local, c.nombre, f.id, f.tipo, f.punto_venta, f.numero, f.fecha, f.total, coalesce(f.es_nc, false)
  from clientes c
  left join facturas_venta f on f.cliente_id = c.id and not f.anulada and f.fecha between p_desde and p_desde + 6
  where c.local is not null
  order by c.local, f.fecha nulls last, f.numero;
end $function$;

revoke all on function public.liquidacion_posberry(date) from public, anon;
grant execute on function public.liquidacion_posberry(date) to authenticated;
revoke all on function public._cliente_local_sugerido(text) from public, anon;
