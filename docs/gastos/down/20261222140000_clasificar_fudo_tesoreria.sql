-- Down de 20261222140000_clasificar_fudo_tesoreria.sql: vuelve a «solo admin» en las lecturas de Clasificar.
create or replace function public.gastos_fudo_etiquetas()
returns table (etiqueta text, texto text, locales text[], gastos bigint, sin_clasificar bigint, a_mano bigint,
               monto numeric, cuenta text, cuenta_nombre text)
language sql stable security invoker set search_path = public as $$
  select x.etiqueta,
         coalesce(e.texto, x.texto),
         x.locales, x.gastos, x.sin_clasificar, x.a_mano, x.monto,
         e.cuenta, cu.nombre
  from (
    select _gastos_fudo_etiqueta(g.fudo_categoria, g.fudo_proveedor) as etiqueta,
           mode() within group (order by coalesce(nullif(btrim(g.fudo_categoria), ''), nullif(btrim(g.fudo_proveedor), ''))) as texto,
           array_agg(distinct g.local order by g.local) as locales,
           count(*) as gastos,
           count(*) filter (where g.cuenta is null) as sin_clasificar,
           count(*) filter (where g.cuenta is not null and not g.cuenta_automatica) as a_mano,
           sum(g.monto) as monto
    from gastos g
    where g.origen = 'fudo' and g.estado <> 'Anulado' and es_admin()
    group by 1
  ) x
  left join gastos_fudo_equivalencias e on e.etiqueta = x.etiqueta
  left join plan_cuentas cu on cu.codigo = e.cuenta
  order by x.sin_clasificar desc, x.gastos desc, 2;
$$;

create or replace function public.gastos_fudo_estado()
returns table (local text, ultimo_ok timestamptz, ultimo_intento timestamptz, ultimo_error text)
language sql stable security invoker set search_path = public as $$
  select l.sucursal,
         (select max(s.creado_en) from gastos_fudo_sync s where s.local = l.sucursal and s.ok),
         u.creado_en,
         case when u.ok then null else u.error end
  from locales_config l
  left join lateral (
    select s.creado_en, s.ok, s.error from gastos_fudo_sync s where s.local = l.sucursal order by s.creado_en desc limit 1
  ) u on true
  where l.tiene_fudo and l.activo is not false and es_admin()
  order by l.orden, l.sucursal;
$$;

drop policy if exists gastos_fudo_equivalencias_clasificar_lee on public.gastos_fudo_equivalencias;
create policy gastos_fudo_equivalencias_admin_lee on public.gastos_fudo_equivalencias for select using (es_admin());
drop policy if exists gastos_fudo_sync_clasificar_lee on public.gastos_fudo_sync;
create policy gastos_fudo_sync_admin_lee on public.gastos_fudo_sync for select using (es_admin());
