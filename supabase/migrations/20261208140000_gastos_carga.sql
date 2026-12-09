-- ============================================================================
-- Gastos G3 (2026-12-08): carga del gasto. Épica Gastos y pagos.
--
-- - Comprobante: tipo (A, B, C, NC, ticket, sin factura), número normalizado
--   (PPPP-NNNNNNNN) y motivo si no hay factura. Una nota de crédito resta.
-- - Factura A (y NC): neto, IVA por alícuota, percepciones e impuestos. El
--   costo de una unidad responsable inscripta es neto + otros impuestos (las
--   percepciones son crédito fiscal); si no, el monto.
-- - Reparto entre unidades (gastos_reparto) en % o en $; sin filas, todo va
--   al local del gasto. v_gastos_costo_unidad da el costo por unidad.
-- - Vencimientos (gastos_vencimientos): siempre al menos uno. Salen del plazo
--   del proveedor (días o cuotas) y se pueden editar.
-- - Proveedor obligatorio en la carga manual, salvo «sin proveedor» con motivo.
-- - Período de imputación (AAAA-MM), por defecto el mes de la factura.
-- - Editar un gasto con pagos pide motivo (queda en historial_cambios).
-- - gastos_posibles_duplicados y gastos_anular (reemplaza a gastos_eliminar:
--   un gasto ya no se borra).
-- Down: docs/gastos/down/20261208140000_gastos_carga.sql
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. Columnas del gasto.
-- ----------------------------------------------------------------------------
alter table public.gastos
  add column if not exists comprobante_tipo     text,
  add column if not exists comprobante_numero   text,
  add column if not exists comprobante_motivo   text,
  add column if not exists sin_proveedor_motivo text,
  add column if not exists neto                 numeric(14,2),
  add column if not exists iva_21               numeric(14,2),
  add column if not exists iva_10_5             numeric(14,2),
  add column if not exists iva_27               numeric(14,2),
  add column if not exists percep_iva           numeric(14,2),
  add column if not exists percep_iibb          numeric(14,2),
  add column if not exists otros_impuestos      numeric(14,2),
  add column if not exists anulado_en           timestamptz,
  add column if not exists anulado_por          uuid references public.profiles(id),
  add column if not exists anulado_motivo       text,
  add column if not exists en_espera            boolean not null default false;

alter table public.gastos drop constraint if exists gastos_comprobante_tipo_check;
alter table public.gastos add constraint gastos_comprobante_tipo_check
  check (comprobante_tipo is null or comprobante_tipo in ('A', 'B', 'C', 'NC', 'ticket', 'sin_factura'));
alter table public.gastos drop constraint if exists gastos_sin_factura_motivo_check;
alter table public.gastos add constraint gastos_sin_factura_motivo_check
  check (comprobante_tipo is distinct from 'sin_factura' or nullif(btrim(comprobante_motivo), '') is not null);
-- El desglose solo en A y NC, y tiene que sumar el monto.
alter table public.gastos drop constraint if exists gastos_desglose_check;
alter table public.gastos add constraint gastos_desglose_check
  check (neto is null or (comprobante_tipo in ('A', 'NC') and monto = round(neto + coalesce(iva_21, 0) + coalesce(iva_10_5, 0)
         + coalesce(iva_27, 0) + coalesce(percep_iva, 0) + coalesce(percep_iibb, 0) + coalesce(otros_impuestos, 0), 2)));

create index if not exists gastos_comprobante_numero_idx on public.gastos (comprobante_numero) where comprobante_numero is not null;
create index if not exists gastos_proveedor_fecha_idx on public.gastos (proveedor_id, fecha) where proveedor_id is not null;

-- «1-123», «0001 00000123», «000100000123» → «0001-00000123». Un número corto (ticket) queda en dígitos.
create or replace function public._comprobante_normalizar(p text)
returns text
language plpgsql
immutable
as $$
declare
  v text := btrim(coalesce(p, ''));
  m text[];
begin
  if v = '' then return null; end if;
  m := regexp_match(v, '^\D*(\d{1,5})\D+(\d{1,8})\D*$');
  if m is not null then
    return case when length(m[1]) < 4 then lpad(m[1], 4, '0') else m[1] end || '-' || lpad(m[2], 8, '0');
  end if;
  v := regexp_replace(v, '\D', '', 'g');
  if length(v) between 9 and 13 then
    return case when length(v) < 12 then lpad(left(v, length(v) - 8), 4, '0') else left(v, length(v) - 8) end || '-' || right(v, 8);
  end if;
  return nullif(v, '');
end;
$$;

-- ¿La unidad registra sin IVA? (su razón social es responsable inscripta)
create or replace function public._gastos_unidad_ri(p_unidad text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from locales_config l join razones_sociales r on r.id = l.razon_social_id
    where l.sucursal = p_unidad and r.condicion_iva = 'RI'
  );
$$;

-- ----------------------------------------------------------------------------
-- 2. Reparto y vencimientos.
-- ----------------------------------------------------------------------------
create table if not exists public.gastos_reparto (
  id         uuid primary key default gen_random_uuid(),
  gasto_id   uuid not null references public.gastos(id) on delete cascade,
  unidad     text not null references public.locales_config(sucursal) on update cascade,
  porcentaje numeric(7,4) check (porcentaje > 0 and porcentaje <= 100),
  importe    numeric(14,2) check (importe > 0),
  check ((porcentaje is null) <> (importe is null)),
  unique (gasto_id, unidad)
);

create table if not exists public.gastos_vencimientos (
  id       uuid primary key default gen_random_uuid(),
  gasto_id uuid not null references public.gastos(id) on delete cascade,
  nro      integer not null check (nro > 0),
  fecha    date,
  importe  numeric(14,2) not null check (importe > 0),
  unique (gasto_id, nro)
);
create index if not exists gastos_vencimientos_fecha_idx on public.gastos_vencimientos (fecha);

alter table public.gastos_reparto enable row level security;
alter table public.gastos_vencimientos enable row level security;
drop policy if exists "gastos_reparto_lectura" on public.gastos_reparto;
create policy "gastos_reparto_lectura" on public.gastos_reparto for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')));
drop policy if exists "gastos_vencimientos_lectura" on public.gastos_vencimientos;
create policy "gastos_vencimientos_lectura" on public.gastos_vencimientos for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')));


-- Todo gasto tiene al menos un vencimiento. Los que entran por otro camino (Fudo,
-- facturas de Compras, recurrentes) arrancan con uno por el total; mientras haya
-- uno solo, sigue al monto y a fecha_vencimiento del gasto.
create or replace function public._gastos_vencimiento_unico()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.monto is null or new.monto <= 0 then
    return new;
  end if;
  if tg_op = 'INSERT' then
    insert into gastos_vencimientos (gasto_id, nro, fecha, importe)
    values (new.id, 1, new.fecha_vencimiento, new.monto)
    on conflict (gasto_id, nro) do nothing;
  elsif (select count(*) from gastos_vencimientos where gasto_id = new.id) = 1 then
    update gastos_vencimientos set fecha = new.fecha_vencimiento, importe = new.monto
    where gasto_id = new.id and (fecha is distinct from new.fecha_vencimiento or importe <> new.monto);
  end if;
  return new;
end;
$$;
drop trigger if exists gastos_vencimiento_unico on public.gastos;
create trigger gastos_vencimiento_unico after insert or update of monto, fecha_vencimiento on public.gastos
  for each row execute function public._gastos_vencimiento_unico();

insert into public.gastos_vencimientos (gasto_id, nro, fecha, importe)
select g.id, 1, g.fecha_vencimiento, g.monto from public.gastos g
where g.monto > 0 and not exists (select 1 from public.gastos_vencimientos v where v.gasto_id = g.id);

-- El historial, después del relleno inicial: si no, cada vencimiento de arranque sería un «alta».
do $$
declare t text;
begin
  foreach t in array array['gastos_reparto', 'gastos_vencimientos'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_historial', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.historial_registrar()',
                   t || '_historial', t);
  end loop;
end $$;

-- Los vencimientos que propone el plazo del proveedor: en cuotas, a N días, o el que vino.
create or replace function public._gastos_vencimientos_por_plazo(
  p_proveedor_id uuid, p_fecha date, p_monto numeric, p_fecha_vencimiento date
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_prov  proveedores%rowtype;
  v_n     integer;
  v_cuota numeric;
  v_res   jsonb := '[]'::jsonb;
begin
  select * into v_prov from proveedores where id = p_proveedor_id;
  if found and v_prov.plazos_cuotas is not null and cardinality(v_prov.plazos_cuotas) > 0 then
    v_n := cardinality(v_prov.plazos_cuotas);
    v_cuota := round(p_monto / v_n, 2);
    for i in 1..v_n loop
      v_res := v_res || jsonb_build_object(
        'fecha', p_fecha + v_prov.plazos_cuotas[i],
        'importe', case when i = v_n then p_monto - v_cuota * (v_n - 1) else v_cuota end);
    end loop;
    return v_res;
  end if;
  if p_fecha_vencimiento is null and found and v_prov.plazo_dias is not null then
    return jsonb_build_array(jsonb_build_object('fecha', p_fecha + v_prov.plazo_dias, 'importe', p_monto));
  end if;
  return jsonb_build_array(jsonb_build_object('fecha', p_fecha_vencimiento, 'importe', p_monto));
end;
$$;

-- Reemplaza los vencimientos de un gasto. Valida que sumen el monto.
create or replace function public._gastos_vencimientos_guardar(p_gasto_id uuid, p_monto numeric, p_vencimientos jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_it    jsonb;
  v_nro   integer := 0;
  v_suma  numeric := 0;
  v_min   date;
begin
  if p_vencimientos is null or jsonb_typeof(p_vencimientos) <> 'array' or jsonb_array_length(p_vencimientos) = 0 then
    raise exception 'Los vencimientos vienen mal armados. Recargá la página.';
  end if;
  if jsonb_array_length(p_vencimientos) > 24 then
    raise exception 'Hasta 24 vencimientos por gasto.';
  end if;
  delete from gastos_vencimientos where gasto_id = p_gasto_id;
  for v_it in select * from jsonb_array_elements(p_vencimientos) order by (value->>'fecha')::date nulls last loop
    v_nro := v_nro + 1;
    if coalesce((v_it->>'importe')::numeric, 0) <= 0 then
      raise exception 'Cada vencimiento tiene que tener un importe mayor a 0.';
    end if;
    if jsonb_array_length(p_vencimientos) > 1 and nullif(v_it->>'fecha', '') is null then
      raise exception 'Con más de un vencimiento, cada uno lleva su fecha.';
    end if;
    insert into gastos_vencimientos (gasto_id, nro, fecha, importe)
    values (p_gasto_id, v_nro, nullif(v_it->>'fecha', '')::date, round((v_it->>'importe')::numeric, 2));
    v_suma := v_suma + round((v_it->>'importe')::numeric, 2);
  end loop;
  if v_suma <> round(p_monto, 2) then
    raise exception 'Los vencimientos suman %, y el gasto es de %.', _compras_pesos_txt(v_suma), _compras_pesos_txt(round(p_monto, 2));
  end if;
  select min(fecha) into v_min from gastos_vencimientos where gasto_id = p_gasto_id;
  update gastos set fecha_vencimiento = v_min where id = p_gasto_id and fecha_vencimiento is distinct from v_min;
end;
$$;

-- Reemplaza el reparto. Sin reparto (o todo a una sola unidad que es el local), no quedan filas.
create or replace function public._gastos_reparto_guardar(p_gasto_id uuid, p_local text, p_monto numeric, p_reparto jsonb)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_it    jsonb;
  v_pct   numeric := 0;
  v_imp   numeric := 0;
  v_modo  text;
  v_n     integer;
begin
  delete from gastos_reparto where gasto_id = p_gasto_id;
  if p_reparto is null or jsonb_typeof(p_reparto) = 'null' or p_reparto = '[]'::jsonb then
    return;
  end if;
  if jsonb_typeof(p_reparto) <> 'array' then
    raise exception 'El reparto viene mal armado. Recargá la página.';
  end if;
  v_n := jsonb_array_length(p_reparto);
  if v_n = 1 and btrim(p_reparto->0->>'unidad') = p_local then
    return;
  end if;
  for v_it in select * from jsonb_array_elements(p_reparto) loop
    if not exists (select 1 from locales_config where sucursal = btrim(v_it->>'unidad') and activo is not false) then
      raise exception 'La unidad % no está en la lista. Recargá la página.', coalesce(v_it->>'unidad', '(vacía)');
    end if;
    if nullif(v_it->>'porcentaje', '') is not null then
      if v_modo = 'importe' then raise exception 'El reparto va todo en %% o todo en $, no mezclado.'; end if;
      v_modo := 'porcentaje';
      v_pct := v_pct + (v_it->>'porcentaje')::numeric;
      insert into gastos_reparto (gasto_id, unidad, porcentaje) values (p_gasto_id, btrim(v_it->>'unidad'), (v_it->>'porcentaje')::numeric);
    else
      if v_modo = 'porcentaje' then raise exception 'El reparto va todo en %% o todo en $, no mezclado.'; end if;
      v_modo := 'importe';
      v_imp := v_imp + round((v_it->>'importe')::numeric, 2);
      insert into gastos_reparto (gasto_id, unidad, importe) values (p_gasto_id, btrim(v_it->>'unidad'), round((v_it->>'importe')::numeric, 2));
    end if;
  end loop;
  if v_modo = 'porcentaje' and abs(v_pct - 100) > 0.001 then
    raise exception 'El reparto suma %: tiene que dar 100 %%.', round(v_pct, 2) || ' %';
  end if;
  if v_modo = 'importe' and v_imp <> round(p_monto, 2) then
    raise exception 'El reparto suma %, y el gasto es de %.', _compras_pesos_txt(v_imp), _compras_pesos_txt(round(p_monto, 2));
  end if;
exception when unique_violation then
  raise exception 'Una unidad aparece dos veces en el reparto.';
end;
$$;

-- ----------------------------------------------------------------------------
-- 3. Costo por unidad.
-- ----------------------------------------------------------------------------
create or replace view public.v_gastos_costo_unidad with (security_invoker = true) as
select g.id as gasto_id, g.fecha, g.periodo, u.unidad, g.cuenta, g.categoria, cu.uso_gastos,
  round(case when g.comprobante_tipo = 'NC' then -1 else 1 end
        * case when g.neto is not null and _gastos_unidad_ri(u.unidad) then g.neto + coalesce(g.otros_impuestos, 0) else g.monto end
        * u.fraccion, 2) as costo
from public.gastos g
left join public.plan_cuentas cu on cu.codigo = g.cuenta
cross join lateral (
  select r.unidad, coalesce(r.porcentaje / 100, r.importe / nullif(g.monto, 0)) as fraccion
  from public.gastos_reparto r where r.gasto_id = g.id
  union all
  select g.local, 1::numeric where not exists (select 1 from public.gastos_reparto r where r.gasto_id = g.id)
) u
where g.estado <> 'Anulado' and not g.en_espera;

-- ----------------------------------------------------------------------------
-- 4. v_gastos: columnas nuevas al final.
-- ----------------------------------------------------------------------------
create or replace view public.v_gastos as
select
  g.id, g.fecha, g.local, g.rubro, g.categoria, g.proveedor_id, g.monto, g.forma_pago, g.estado,
  g.observaciones, g.created_at, g.origen, g.fecha_vencimiento,
  g.fudo_id, g.fudo_categoria, g.fudo_proveedor, g.fudo_estado, g.fudo_revisar, g.fudo_sincronizado_en,
  g.recurrente_id, g.periodo, g.a_confirmar,
  pr.nombre as proveedor_nombre,
  pc.nombre as creado_por_nombre,
  f.id as factura_id,
  f.numero as factura_numero,
  ped.numero as factura_pedido_numero,
  coalesce(pg.pagado, 0) as pagado,
  greatest(g.monto - coalesce(pg.pagado, 0), 0) as saldo,
  coalesce(pg.pagos, 0) as pagos,
  coalesce(adj.adjuntos, 0) as adjuntos,
  (g.estado in ('Pendiente de pago', 'Parcial') and g.fecha_vencimiento < current_date) as vencido,
  up.fecha as fecha_pago,
  up.caja,
  up.comprobante_url,
  up.forma_pago as ultimo_pago_forma,
  pp.nombre as pagado_por_nombre,
  g.fudo_descripcion,
  g.cuenta,
  cu.nombre as cuenta_nombre,
  cu.uso_gastos,
  g.cuenta_automatica,
  -- G3
  g.comprobante_tipo, g.comprobante_numero, g.comprobante_motivo, g.sin_proveedor_motivo,
  g.neto, g.iva_21, g.iva_10_5, g.iva_27, g.percep_iva, g.percep_iibb, g.otros_impuestos,
  g.anulado_en, g.anulado_motivo, pa.nombre as anulado_por_nombre, g.en_espera,
  case when g.comprobante_tipo = 'NC' then -1 else 1 end as signo,
  coalesce(co.costo, 0) as costo,
  coalesce(rep.reparto, '[]'::jsonb) as reparto,
  coalesce(ven.vencimientos, '[]'::jsonb) as vencimientos
from gastos g
left join plan_cuentas cu on cu.codigo = g.cuenta
left join proveedores pr on pr.id = g.proveedor_id
left join profiles pc on pc.id = g.created_by
left join profiles pa on pa.id = g.anulado_por
left join compras_facturas f on f.gasto_id = g.id
left join compras_pedidos ped on ped.id = f.pedido_id
left join lateral (
  select sum(p.monto) as pagado, count(*) as pagos
  from gastos_pagos p where p.gasto_id = g.id and p.anulado_en is null
) pg on true
left join lateral (
  select p.fecha, p.caja, p.comprobante_url, p.forma_pago, p.registrado_por
  from gastos_pagos p where p.gasto_id = g.id and p.anulado_en is null
  order by p.fecha desc, p.created_at desc limit 1
) up on true
left join profiles pp on pp.id = up.registrado_por
left join lateral (
  select count(*) as adjuntos from gastos_adjuntos a where a.gasto_id = g.id
) adj on true
left join lateral (
  select sum(c.costo) as costo from v_gastos_costo_unidad c where c.gasto_id = g.id
) co on true
left join lateral (
  select jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) order by r.unidad) as reparto
  from gastos_reparto r where r.gasto_id = g.id
) rep on true
left join lateral (
  select jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) order by v.nro) as vencimientos
  from gastos_vencimientos v where v.gasto_id = g.id
) ven on true
where es_admin();

-- ----------------------------------------------------------------------------
-- 5. Listado y resúmenes: buscar por número; la NC resta; el total es el costo.
-- ----------------------------------------------------------------------------
create or replace function public.gastos_listar(
  p_desde date default null,
  p_hasta date default null,
  p_estado text default 'todos',
  p_local text default null,
  p_q text default null,
  p_origen text default null,
  p_orden text default 'nuevos',
  p_cuenta text default null
)
returns setof public.v_gastos
language sql
stable
set search_path = public
as $$
  select v.*
  from v_gastos v
  where (p_desde is null or v.fecha >= p_desde)
    and (p_hasta is null or v.fecha <= p_hasta)
    and case coalesce(p_estado, 'todos')
          when 'pendientes' then v.estado in ('Pendiente de pago', 'Parcial')
          when 'pagados' then v.estado = 'Pagado'
          when 'anulados' then v.estado = 'Anulado'
          else true
        end
    and (nullif(btrim(p_local), '') is null or v.local = btrim(p_local)
         or exists (select 1 from jsonb_array_elements(v.reparto) r where r->>'unidad' = btrim(p_local)))
    and (nullif(btrim(p_origen), '') is null or v.origen = btrim(p_origen))
    and case coalesce(nullif(btrim(p_cuenta), ''), '')
          when '' then true
          when 'sin' then v.cuenta is null
          when 'otros' then v.uso_gastos = 'otro_pago'
          else v.cuenta = btrim(p_cuenta) or v.cuenta like btrim(p_cuenta) || '.%'
        end
    and (
      nullif(btrim(p_q), '') is null
      or strpos(
        _gastos_norm(concat_ws(' ', v.proveedor_nombre, v.cuenta_nombre, v.categoria, v.rubro, v.local, v.observaciones,
                               v.factura_numero, v.fudo_descripcion, v.fudo_categoria, v.fudo_proveedor,
                               v.comprobante_numero, regexp_replace(coalesce(v.comprobante_numero, ''), '\D', '', 'g'),
                               case when v.factura_pedido_numero is not null
                                    then 'P-' || lpad(v.factura_pedido_numero::text, 4, '0') end)),
        _gastos_norm(btrim(p_q))
      ) > 0
    )
  order by
    case when p_orden = 'viejos' then v.fecha end asc,
    case when p_orden is distinct from 'viejos' then v.fecha end desc,
    v.created_at desc,
    v.id desc;
$$;

create or replace function public.gastos_resumen(
  p_desde date default null,
  p_hasta date default null,
  p_estado text default 'todos',
  p_local text default null,
  p_q text default null,
  p_origen text default null,
  p_cuenta text default null
)
returns jsonb
language sql
stable
set search_path = public
as $$
  with periodo as (
    select monto, costo, signo, uso_gastos, cuenta, origen from v_gastos
    where estado <> 'Anulado' and (p_desde is null or fecha >= p_desde) and (p_hasta is null or fecha <= p_hasta)
  )
  select jsonb_build_object(
    'pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial')), 0),
    'pendientes_count', (select count(*) from v_gastos where estado in ('Pendiente de pago', 'Parcial')),
    'pagado_periodo', coalesce((
      select sum(p.monto)
      from gastos_pagos p
      join v_gastos g on g.id = p.gasto_id
      where p.anulado_en is null and g.estado <> 'Anulado'
        and (p_desde is null or p.fecha >= p_desde) and (p_hasta is null or p.fecha <= p_hasta)
    ), 0),
    'total_periodo', coalesce((select sum(costo) from periodo where uso_gastos is distinct from 'otro_pago'), 0),
    'gastos_periodo', (select count(*) from periodo where uso_gastos is distinct from 'otro_pago'),
    'otros_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'otro_pago'), 0),
    'otros_count', (select count(*) from periodo where uso_gastos = 'otro_pago'),
    'sin_clasificar_count', (select count(*) from periodo where cuenta is null),
    'filtrado_total', coalesce((select sum(signo * monto) from gastos_listar(p_desde, p_hasta, p_estado, p_local, p_q, p_origen, 'nuevos', p_cuenta) where estado <> 'Anulado'), 0)
  );
$$;

create or replace function public.gastos_pendientes_resumen(
  p_desde date default null,
  p_hasta date default null,
  p_local text default null,
  p_q text default null
)
returns table (local text, cantidad bigint, total numeric, vencidos bigint)
language sql
stable
set search_path = public
as $$
  select g.local, count(*), coalesce(sum(g.signo * g.saldo), 0), count(*) filter (where g.vencido)
  from gastos_listar(p_desde, p_hasta, 'pendientes', p_local, p_q, null, 'viejos') g
  group by g.local
  order by g.local;
$$;

-- ----------------------------------------------------------------------------
-- 6. Duplicados y anular.
-- ----------------------------------------------------------------------------
create or replace function public.gastos_posibles_duplicados(
  p_proveedor_id uuid default null,
  p_numero text default null,
  p_monto numeric default null,
  p_fecha date default null,
  p_excluir uuid default null
)
returns table (id uuid, fecha date, monto numeric, comprobante_numero text, local text, motivo text)
language sql
stable
security definer
set search_path = public
as $$
  select g.id, g.fecha, g.monto, g.comprobante_numero, g.local,
         case when _comprobante_normalizar(p_numero) is not null and g.comprobante_numero = _comprobante_normalizar(p_numero)
              then 'numero' else 'importe' end
  from gastos g
  where es_admin()
    and p_proveedor_id is not null and g.proveedor_id = p_proveedor_id
    and g.estado <> 'Anulado'
    and (p_excluir is null or g.id <> p_excluir)
    and ((_comprobante_normalizar(p_numero) is not null and g.comprobante_numero = _comprobante_normalizar(p_numero))
         or (p_monto is not null and p_fecha is not null and g.monto = round(p_monto, 2) and abs(g.fecha - p_fecha) < 7))
  order by g.fecha desc
  limit 5;
$$;
revoke all on function public.gastos_posibles_duplicados(uuid, text, numeric, date, uuid) from public, anon;
grant execute on function public.gastos_posibles_duplicados(uuid, text, numeric, date, uuid) to authenticated;

create or replace function public.gastos_anular(p_id uuid default null, p_motivo text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gasto   gastos%rowtype;
  v_factura compras_facturas%rowtype;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede anular gastos.';
  end if;
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Contá por qué se anula el gasto.';
  end if;
  select * into v_gasto from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Recargá la página.';
  end if;
  if v_gasto.estado = 'Anulado' then
    return;
  end if;
  select * into v_factura from compras_facturas where gasto_id = v_gasto.id;
  if found then
    raise exception 'Este gasto salió de la factura %: no se anula desde acá. Si la factura está mal, anulala.', v_factura.numero;
  end if;
  if v_gasto.origen = 'fudo' then
    raise exception 'Este gasto viene de Fudo: no se anula desde acá. Si está mal, se anula en Fudo.';
  end if;
  if exists (select 1 from gastos_pagos where gasto_id = v_gasto.id and anulado_en is null) then
    raise exception 'Este gasto tiene pagos registrados: anulalos antes de anular el gasto.';
  end if;
  perform _motivo(p_motivo);
  update gastos
    set estado = 'Anulado', anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo), a_confirmar = false
    where id = v_gasto.id;
  perform _motivo(null);
end;
$$;
revoke all on function public.gastos_anular(uuid, text) from public, anon;
grant execute on function public.gastos_anular(uuid, text) to authenticated;

drop function if exists public.gastos_eliminar(uuid);

-- ----------------------------------------------------------------------------
-- 7. gastos_guardar con comprobante, IVA, período, reparto y vencimientos.
-- ----------------------------------------------------------------------------
drop function if exists public.gastos_guardar(uuid, date, text, text, uuid, numeric, text, text, jsonb, date);
create or replace function public.gastos_guardar(
  p_id uuid default null,
  p_fecha date default null,
  p_local text default null,
  p_cuenta text default null,
  p_proveedor_id uuid default null,
  p_monto numeric default null,
  p_forma_pago text default null,
  p_observaciones text default null,
  p_pago jsonb default null,
  p_fecha_vencimiento date default null,
  -- G3
  p_comprobante jsonb default null,          -- {tipo, numero, motivo, neto, iva_21, iva_10_5, iva_27, percep_iva, percep_iibb, otros}
  p_sin_proveedor_motivo text default null,
  p_periodo text default null,               -- AAAA-MM; vacío = el mes de la fecha
  p_reparto jsonb default null,              -- [{unidad, porcentaje}] o [{unidad, importe}]; null = no se toca al editar
  p_vencimientos jsonb default null,         -- [{fecha, importe}]; null = el plazo del proveedor (alta) o no se toca (edición)
  p_motivo text default null                 -- obligatorio si el gasto ya tiene pagos
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gasto   gastos%rowtype;
  v_factura compras_facturas%rowtype;
  v_id      uuid;
  v_monto   numeric := round(p_monto, 2);
  v_pagado  numeric;
  v_cuenta  text := nullif(btrim(p_cuenta), '');
  v_c       jsonb := coalesce(p_comprobante, '{}'::jsonb);
  v_tipo    text := nullif(btrim(v_c->>'tipo'), '');
  v_numero  text := _comprobante_normalizar(v_c->>'numero');
  v_cmotivo text := nullif(btrim(v_c->>'motivo'), '');
  v_neto    numeric := round(nullif(v_c->>'neto', '')::numeric, 2);
  v_i21     numeric := round(nullif(v_c->>'iva_21', '')::numeric, 2);
  v_i105    numeric := round(nullif(v_c->>'iva_10_5', '')::numeric, 2);
  v_i27     numeric := round(nullif(v_c->>'iva_27', '')::numeric, 2);
  v_piva    numeric := round(nullif(v_c->>'percep_iva', '')::numeric, 2);
  v_piibb   numeric := round(nullif(v_c->>'percep_iibb', '')::numeric, 2);
  v_otros   numeric := round(nullif(v_c->>'otros', '')::numeric, 2);
  v_spmot   text := nullif(btrim(p_sin_proveedor_motivo), '');
  v_periodo text := nullif(btrim(p_periodo), '');
  v_suma    numeric;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede cargar gastos.';
  end if;
  if p_fecha is null then
    raise exception 'Elegí la fecha del gasto.';
  end if;
  if nullif(btrim(p_local), '') is null then
    raise exception 'Elegí el local al que corresponde el gasto.';
  end if;
  if v_monto is null or v_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a 0.';
  end if;
  if nullif(btrim(p_forma_pago), '') is null then
    raise exception 'Elegí la forma de pago.';
  end if;
  if v_periodo is not null and v_periodo !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'El período va como AAAA-MM (por ejemplo 2026-10).';
  end if;

  -- Comprobante (si viene; en el alta manual es obligatorio, más abajo).
  if p_comprobante is not null then
    if v_tipo is null or v_tipo not in ('A', 'B', 'C', 'NC', 'ticket', 'sin_factura') then
      raise exception 'Elegí el tipo de comprobante.';
    end if;
    if v_tipo in ('A', 'B', 'C', 'NC') and v_numero is null then
      raise exception 'Falta el número del comprobante.';
    end if;
    if v_tipo = 'sin_factura' and v_cmotivo is null then
      raise exception 'Contá por qué no hay factura.';
    end if;
    if v_tipo not in ('A', 'NC') or v_neto is null then
      v_neto := null; v_i21 := null; v_i105 := null; v_i27 := null; v_piva := null; v_piibb := null; v_otros := null;
    else
      v_suma := v_neto + coalesce(v_i21, 0) + coalesce(v_i105, 0) + coalesce(v_i27, 0) + coalesce(v_piva, 0)
                + coalesce(v_piibb, 0) + coalesce(v_otros, 0);
      if v_suma <> v_monto then
        raise exception 'El neto, el IVA y los impuestos suman %, y el monto es %.', _compras_pesos_txt(v_suma), _compras_pesos_txt(v_monto);
      end if;
    end if;
    if v_tipo <> 'sin_factura' then v_cmotivo := null; end if;
  end if;

  if p_proveedor_id is not null then
    v_spmot := null;
  end if;

  -- Alta
  if p_id is null then
    if v_cuenta is null then
      raise exception 'Elegí la cuenta del gasto.';
    end if;
    if p_comprobante is null then
      raise exception 'Elegí el tipo de comprobante.';
    end if;
    if p_proveedor_id is null and v_spmot is null then
      raise exception 'Elegí el proveedor, o marcá «Sin proveedor» y contá por qué.';
    end if;
    if not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
      raise exception 'Ese local no está en la lista de locales. Recargá la página y elegí de nuevo.';
    end if;
    if p_pago is not null and (
      nullif(p_pago->>'fecha_pago', '') is null or nullif(btrim(p_pago->>'caja'), '') is null
    ) then
      raise exception 'Para cargarlo como pagado, elegí la fecha de pago y la caja.';
    end if;

    insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, observaciones,
                        created_by, fecha_vencimiento, origen, periodo,
                        comprobante_tipo, comprobante_numero, comprobante_motivo, sin_proveedor_motivo,
                        neto, iva_21, iva_10_5, iva_27, percep_iva, percep_iibb, otros_impuestos)
    values (
      p_fecha, btrim(p_local), v_cuenta, p_proveedor_id, v_monto,
      btrim(p_forma_pago), 'Pendiente de pago', nullif(btrim(p_observaciones), ''), auth.uid(),
      p_fecha_vencimiento, 'manual', coalesce(v_periodo, to_char(p_fecha, 'YYYY-MM')),
      v_tipo, v_numero, v_cmotivo, v_spmot,
      v_neto, v_i21, v_i105, v_i27, v_piva, v_piibb, v_otros
    )
    returning id into v_id;

    perform _gastos_reparto_guardar(v_id, btrim(p_local), v_monto, p_reparto);
    perform _gastos_vencimientos_guardar(v_id, v_monto,
      coalesce(p_vencimientos, _gastos_vencimientos_por_plazo(p_proveedor_id, p_fecha, v_monto, p_fecha_vencimiento)));

    if p_pago is not null then
      insert into gastos_pagos (gasto_id, fecha, monto, forma_pago, caja, comprobante_url, registrado_por)
      values (v_id, (p_pago->>'fecha_pago')::date, v_monto, btrim(p_forma_pago), btrim(p_pago->>'caja'),
              nullif(btrim(p_pago->>'comprobante_url'), ''), auth.uid());
      perform gastos_recalcular_estado(v_id);
    end if;
    return v_id;
  end if;

  -- Edición
  select * into v_gasto from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Puede que alguien lo haya eliminado: recargá la página.';
  end if;
  if v_gasto.estado = 'Anulado' then
    raise exception 'Este gasto está anulado: no se edita.';
  end if;
  -- Un gasto de Fudo se clasifica en la app (o queda sin clasificar); el resto lo manda Fudo.
  if v_gasto.origen = 'fudo' then
    if v_monto <> v_gasto.monto or p_proveedor_id is distinct from v_gasto.proveedor_id
       or p_fecha <> v_gasto.fecha or btrim(p_local) <> v_gasto.local then
      raise exception 'Este gasto viene de Fudo: el monto, la fecha, el local y el proveedor se corrigen en Fudo.';
    end if;
  else
    if v_cuenta is null then
      raise exception 'Elegí la cuenta del gasto.';
    end if;
    -- Los que ya se cargaron con el modelo nuevo siguen pidiendo proveedor o motivo.
    if (v_gasto.comprobante_tipo is not null or p_comprobante is not null)
       and v_gasto.origen in ('manual', 'recurrente') and p_proveedor_id is null and v_spmot is null then
      raise exception 'Elegí el proveedor, o marcá «Sin proveedor» y contá por qué.';
    end if;
  end if;

  select * into v_factura from compras_facturas where gasto_id = v_gasto.id;
  if found and (v_monto <> v_gasto.monto or p_proveedor_id is distinct from v_gasto.proveedor_id) then
    raise exception 'Este gasto salió de la factura %: el monto y el proveedor se corrigen en la factura.', v_factura.numero;
  end if;

  if btrim(p_local) <> v_gasto.local
     and not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
    raise exception 'Ese local no está en la lista de locales. Recargá la página y elegí de nuevo.';
  end if;

  select coalesce(sum(monto), 0) into v_pagado from gastos_pagos where gasto_id = v_gasto.id and anulado_en is null;
  if v_monto < v_pagado then
    raise exception 'Ya se pagaron % de este gasto: el monto no puede ser menor. Si un pago está mal, anulalo primero.',
      _compras_pesos_txt(v_pagado);
  end if;
  if v_pagado > 0 then
    if nullif(btrim(p_motivo), '') is null then
      raise exception 'Este gasto ya tiene pagos: contá por qué lo cambiás.';
    end if;
    perform _motivo(p_motivo);
  end if;
  if p_vencimientos is null and v_monto <> v_gasto.monto
     and (select count(*) from gastos_vencimientos where gasto_id = v_gasto.id) > 1 then
    raise exception 'Cambió el monto: revisá los vencimientos para que sumen el total.';
  end if;

  update gastos
    set fecha = p_fecha,
        local = btrim(p_local),
        cuenta = v_cuenta,
        proveedor_id = p_proveedor_id,
        monto = v_monto,
        forma_pago = btrim(p_forma_pago),
        observaciones = nullif(btrim(p_observaciones), ''),
        fecha_vencimiento = case when p_vencimientos is null then p_fecha_vencimiento else fecha_vencimiento end,
        a_confirmar = false,
        periodo = coalesce(v_periodo, periodo, to_char(p_fecha, 'YYYY-MM')),
        sin_proveedor_motivo = v_spmot,
        comprobante_tipo = case when p_comprobante is null then comprobante_tipo else v_tipo end,
        comprobante_numero = case when p_comprobante is null then comprobante_numero else v_numero end,
        comprobante_motivo = case when p_comprobante is null then comprobante_motivo else v_cmotivo end,
        neto = case when p_comprobante is null then neto else v_neto end,
        iva_21 = case when p_comprobante is null then iva_21 else v_i21 end,
        iva_10_5 = case when p_comprobante is null then iva_10_5 else v_i105 end,
        iva_27 = case when p_comprobante is null then iva_27 else v_i27 end,
        percep_iva = case when p_comprobante is null then percep_iva else v_piva end,
        percep_iibb = case when p_comprobante is null then percep_iibb else v_piibb end,
        otros_impuestos = case when p_comprobante is null then otros_impuestos else v_otros end
    where id = v_gasto.id;

  if p_reparto is not null then
    perform _gastos_reparto_guardar(v_gasto.id, btrim(p_local), v_monto, p_reparto);
  end if;
  if p_vencimientos is not null then
    perform _gastos_vencimientos_guardar(v_gasto.id, v_monto, p_vencimientos);
  end if;

  perform gastos_recalcular_estado(v_gasto.id);
  perform _motivo(null);
  return v_gasto.id;
end;
$$;
revoke all on function public.gastos_guardar(uuid, date, text, text, uuid, numeric, text, text, jsonb, date, jsonb, text, text, jsonb, jsonb, text) from public, anon;
grant execute on function public.gastos_guardar(uuid, date, text, text, uuid, numeric, text, text, jsonb, date, jsonb, text, text, jsonb, jsonb, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 8. Gasto que se repite: proveedor obligatorio (base: 20261111180000_gastos_cuentas).
-- ----------------------------------------------------------------------------
create or replace function public.gastos_recurrente_guardar(
  p_id uuid default null,
  p_nombre text default null,
  p_local text default null,
  p_cuenta text default null,
  p_proveedor_id uuid default null,
  p_monto numeric default null,
  p_monto_variable boolean default false,
  p_forma_pago text default null,
  p_dia_del_mes int default null,
  p_dias_para_vencer int default null,
  p_desde date default null,
  p_hasta date default null,
  p_observaciones text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id     uuid;
  v_cuenta text := nullif(btrim(p_cuenta), '');
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede cargar gastos que se repiten.';
  end if;
  if nullif(btrim(p_nombre), '') is null then
    raise exception 'Poné un nombre, por ejemplo "Alquiler San Lorenzo".';
  end if;
  if not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
    raise exception 'Elegí el local.';
  end if;
  if v_cuenta is null then
    raise exception 'Elegí la cuenta del gasto.';
  end if;
  -- G3: el proveedor es obligatorio (se puede dar de alta rápido desde el formulario).
  if p_proveedor_id is null then
    raise exception 'Elegí el proveedor del gasto que se repite (si no está, dalo de alta).';
  end if;
  -- Al editar, la cuenta que ya tenía se acepta aunque haya dejado de usarse en Gastos.
  if not _gastos_cuenta_valida(v_cuenta)
     and not exists (select 1 from gastos_recurrentes where id = p_id and cuenta = v_cuenta) then
    raise exception 'La cuenta % no se usa en Gastos. Elegí otra.', v_cuenta;
  end if;
  if p_monto is null or p_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a 0.';
  end if;
  if nullif(btrim(p_forma_pago), '') is null then
    raise exception 'Elegí la forma de pago.';
  end if;
  if p_dia_del_mes is null or p_dia_del_mes not between 1 and 31 then
    raise exception 'El día del mes va del 1 al 31.';
  end if;
  if p_dias_para_vencer is not null and p_dias_para_vencer not between 0 and 120 then
    raise exception 'Los días para vencer van de 0 a 120.';
  end if;
  if p_desde is null then
    raise exception 'Elegí desde cuándo se repite.';
  end if;
  if p_hasta is not null and p_hasta < p_desde then
    raise exception 'La fecha de fin no puede ser antes del inicio.';
  end if;

  if p_id is null then
    insert into gastos_recurrentes (nombre, local, cuenta, proveedor_id, monto, monto_variable, forma_pago,
                                    dia_del_mes, dias_para_vencer, desde, hasta, observaciones, creado_por)
    values (btrim(p_nombre), btrim(p_local), v_cuenta, p_proveedor_id, round(p_monto, 2),
            coalesce(p_monto_variable, false), btrim(p_forma_pago), p_dia_del_mes, p_dias_para_vencer, p_desde, p_hasta,
            nullif(btrim(p_observaciones), ''), auth.uid())
    returning id into v_id;
    return v_id;
  end if;

  -- Editar no toca los gastos ya generados: cambia los que vienen.
  update gastos_recurrentes
    set nombre = btrim(p_nombre), local = btrim(p_local), cuenta = v_cuenta,
        proveedor_id = p_proveedor_id, monto = round(p_monto, 2), monto_variable = coalesce(p_monto_variable, false),
        forma_pago = btrim(p_forma_pago), dia_del_mes = p_dia_del_mes, dias_para_vencer = p_dias_para_vencer,
        desde = p_desde, hasta = p_hasta, observaciones = nullif(btrim(p_observaciones), ''), updated_at = now()
    where id = p_id
    returning id into v_id;
  if v_id is null then
    raise exception 'No encontramos ese gasto que se repite. Recargá la página.';
  end if;
  return v_id;
end;
$$;

