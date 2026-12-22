-- Clasificar gastos de Fudo para el rol de Administración y Tesorería (Ceci).
--
-- Guardar una regla (gastos_fudo_equivalencia_guardar) ya aceptaba _gastos_clasificar(), pero las lecturas
-- seguían pidiendo es_admin(): Ceci veía Gastos › Clasificar vacío y no le llegaban los avisos de
-- «no se pudo actualizar Fudo». Ahora:
--   - gastos_fudo_etiquetas(): quien tiene la pantalla Clasificar (_gastos_clasificar()).
--   - gastos_fudo_estado(): quien ve Gastos o clasifica (el aviso sale en Gastos y en Clasificar).
--   - gastos_fudo_equivalencias y gastos_fudo_sync: la política «solo admin» pasa a _gastos_clasificar().
-- Las dos funciones pasan a security definer con el control adentro: así no dependen de que quien
-- clasifica también lea la tabla gastos por RLS. Siguen siendo STABLE (las deja pasar «Ver como»).
-- Down: docs/gastos/down/20261222140000_clasificar_fudo_tesoreria.sql

create or replace function public.gastos_fudo_etiquetas()
returns table (etiqueta text, texto text, locales text[], gastos bigint, sin_clasificar bigint, a_mano bigint,
               monto numeric, cuenta text, cuenta_nombre text)
language sql stable security definer set search_path = public as $$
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
    where g.origen = 'fudo' and g.estado <> 'Anulado' and _gastos_clasificar()
    group by 1
  ) x
  left join gastos_fudo_equivalencias e on e.etiqueta = x.etiqueta
  left join plan_cuentas cu on cu.codigo = e.cuenta
  order by x.sin_clasificar desc, x.gastos desc, 2;
$$;
revoke execute on function public.gastos_fudo_etiquetas() from public, anon;
grant execute on function public.gastos_fudo_etiquetas() to authenticated;

create or replace function public.gastos_fudo_estado()
returns table (local text, ultimo_ok timestamptz, ultimo_intento timestamptz, ultimo_error text)
language sql stable security definer set search_path = public as $$
  select l.sucursal,
         (select max(s.creado_en) from gastos_fudo_sync s where s.local = l.sucursal and s.ok),
         u.creado_en,
         case when u.ok then null else u.error end
  from locales_config l
  left join lateral (
    select s.creado_en, s.ok, s.error from gastos_fudo_sync s where s.local = l.sucursal order by s.creado_en desc limit 1
  ) u on true
  where l.tiene_fudo and l.activo is not false and (_gastos_ver() or _gastos_clasificar())
  order by l.orden, l.sucursal;
$$;
revoke execute on function public.gastos_fudo_estado() from public, anon;
grant execute on function public.gastos_fudo_estado() to authenticated;

drop policy if exists gastos_fudo_equivalencias_admin_lee on public.gastos_fudo_equivalencias;
drop policy if exists gastos_fudo_equivalencias_clasificar_lee on public.gastos_fudo_equivalencias;
create policy gastos_fudo_equivalencias_clasificar_lee on public.gastos_fudo_equivalencias
  for select to authenticated using ((select _gastos_clasificar()));

drop policy if exists gastos_fudo_sync_admin_lee on public.gastos_fudo_sync;
drop policy if exists gastos_fudo_sync_clasificar_lee on public.gastos_fudo_sync;
create policy gastos_fudo_sync_clasificar_lee on public.gastos_fudo_sync
  for select to authenticated using ((select _gastos_clasificar()));
