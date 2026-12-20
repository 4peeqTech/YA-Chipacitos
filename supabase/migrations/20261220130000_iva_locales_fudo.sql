-- IVA de las ventas de los locales con Fudo (20-12), para la salida de la semana del 28.
--
-- Nico (respuesta 4): la posición de IVA de cada razón social tiene que tener las ventas
-- facturadas de los locales. Fudo trae la factura electrónica de cada venta
-- (/commercial-documents), con el neto, el IVA y el tipo AFIP: el IVA sale exacto, sin
-- dividir por 1,21. Se importan junto con los cobros de Fudo (solo lectura de Fudo) y se
-- suman al débito de la razón social del local, agrupados por día.

-- 1. Los comprobantes
create table if not exists public.fudo_comprobantes (
  id           uuid primary key default gen_random_uuid(),
  local        text not null,
  fudo_id      text not null,
  fecha        date not null,
  tipo         text not null,
  punto_venta  integer,
  numero       text,
  neto         numeric(14, 2) not null default 0,
  iva          numeric(14, 2) not null default 0,
  total        numeric(14, 2) not null default 0,
  cae          text,
  importado_en timestamptz not null default now(),
  unique (local, fudo_id)
);
comment on table public.fudo_comprobantes is
  'Facturas electrónicas de las ventas de los locales con Fudo (20-12). Las trae la importación de cobros de Fudo; suman al débito de la posición de IVA.';
create index if not exists fudo_comprobantes_fecha on public.fudo_comprobantes (fecha, local);

alter table public.fudo_comprobantes enable row level security;
drop policy if exists "fudo_comprobantes_lectura" on public.fudo_comprobantes;
create policy "fudo_comprobantes_lectura" on public.fudo_comprobantes for select to authenticated
  using ((select _tesoreria_ver()));
revoke all on table public.fudo_comprobantes from anon;
revoke insert, update, delete, truncate on table public.fudo_comprobantes from authenticated;

-- 2. Guardar lo que trae Fudo: se actualiza por (local, fudo_id); nada se borra.
create or replace function public.fudo_comprobantes_aplicar(p_local text, p_filas jsonb)
returns integer
language plpgsql volatile security definer set search_path = public as $$
declare
  v_n integer;
begin
  if not (es_admin() or coalesce(auth.role(), '') = 'service_role') then
    raise exception 'Los comprobantes de Fudo los guarda la importación.';
  end if;
  if nullif(btrim(p_local), '') is null then
    raise exception 'Falta el local.';
  end if;
  insert into fudo_comprobantes (local, fudo_id, fecha, tipo, punto_venta, numero, neto, iva, total, cae, importado_en)
  select btrim(p_local), x.fudo_id, x.fecha, x.tipo, x.punto_venta, x.numero,
         round(coalesce(x.neto, 0), 2), round(coalesce(x.iva, 0), 2), round(coalesce(x.total, 0), 2), x.cae, now()
  from jsonb_to_recordset(coalesce(p_filas, '[]'::jsonb))
    as x(fudo_id text, fecha date, tipo text, punto_venta integer, numero text, neto numeric, iva numeric, total numeric, cae text)
  where x.fudo_id is not null and x.fecha is not null and x.tipo is not null
  on conflict (local, fudo_id) do update
    set fecha = excluded.fecha, tipo = excluded.tipo, punto_venta = excluded.punto_venta, numero = excluded.numero,
        neto = excluded.neto, iva = excluded.iva, total = excluded.total, cae = excluded.cae, importado_en = now();
  get diagnostics v_n = row_count;
  return v_n;
end $$;
revoke execute on function public.fudo_comprobantes_aplicar(text, jsonb) from public, anon;
grant execute on function public.fudo_comprobantes_aplicar(text, jsonb) to authenticated, service_role;

-- 3. Posición de IVA: el débito suma las ventas facturadas de los locales con Fudo. Devuelve también
--    cuántos comprobantes hay en cada fila (las de Fudo agrupan un día): cambia la firma.
drop function if exists public.gastos_posicion_iva(text, text);
CREATE OR REPLACE FUNCTION public.gastos_posicion_iva(p_mes text, p_unidad_mayorista text)
 RETURNS TABLE(lado text, razon_social_id uuid, razon_social text, condicion_iva text, documento_id uuid, fecha date, tipo text, numero text, contraparte text, unidad text, neto numeric, iva numeric, percepcion numeric, total numeric, cantidad integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver la posición de IVA.';
  end if;
  if p_mes is null or p_mes !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'El mes tiene que ser AAAA-MM.';
  end if;

  return query
  -- Crédito: facturas A y NC de compras imputadas al mes (sin desglose: neto null, la app avisa).
  select 'credito'::text, rs.id, rs.nombre, rs.condicion_iva,
         g.id, g.fecha, g.comprobante_tipo, g.comprobante_numero,
         coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'Sin proveedor'), g.local,
         g.neto, coalesce(g.iva_21, 0) + coalesce(g.iva_10_5, 0) + coalesce(g.iva_27, 0), coalesce(g.percep_iva, 0), g.monto, 1
  from gastos g
  left join locales_config l on l.sucursal = g.local
  left join razones_sociales rs on rs.id = l.razon_social_id
  left join proveedores pr on pr.id = g.proveedor_id
  where g.periodo = p_mes
    and g.comprobante_tipo in ('A', 'NC')
    and g.estado <> 'Anulado' and g.anulado_en is null and not g.en_espera

  union all
  -- Débito: comprobantes de venta de Posberry del mes, de la razón social del mayorista.
  -- Vienen todos (también los «sin factura», PSP/NCP); la app separa los que llevan IVA.
  select 'debito', rs.id, rs.nombre, rs.condicion_iva,
         f.id, f.fecha, f.tipo,
         case when f.numero is null then null
              else coalesce(lpad(f.punto_venta::text, 4, '0') || '-', '') || lpad(f.numero::text, 8, '0') end,
         c.nombre, p_unidad_mayorista,
         f.neto, f.impuestos, 0::numeric, f.total, 1
  from facturas_venta f
  join clientes c on c.id = f.cliente_id
  left join locales_config l on l.sucursal = p_unidad_mayorista
  left join razones_sociales rs on rs.id = l.razon_social_id
  where to_char(f.fecha, 'YYYY-MM') = p_mes and not f.anulada

  union all
  -- Débito de los locales con Fudo (20-12): sus facturas electrónicas (fudo_comprobantes), agrupadas
  -- por local, día y tipo (son cientos por día). Fudo trae el IVA de cada una.
  select 'debito', rs.id, rs.nombre, rs.condicion_iva,
         md5('fudo|' || c.local || '|' || c.fecha || '|' || c.tipo)::uuid, c.fecha, c.tipo,
         count(*) || case when count(*) = 1 then ' comprobante' else ' comprobantes' end,
         'Ventas de ' || c.local || ' (Fudo)', c.local,
         sum(c.neto), sum(c.iva), 0::numeric, sum(c.total), count(*)::integer
  from fudo_comprobantes c
  left join locales_config l on l.sucursal = c.local
  left join razones_sociales rs on rs.id = l.razon_social_id
  where to_char(c.fecha, 'YYYY-MM') = p_mes
  group by rs.id, rs.nombre, rs.condicion_iva, c.local, c.fecha, c.tipo
  order by 1, 6, 5;
end;
$function$;
revoke execute on function public.gastos_posicion_iva(text, text) from public, anon;
grant execute on function public.gastos_posicion_iva(text, text) to authenticated;
