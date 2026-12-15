-- ============================================================================
-- Cuenta corriente de clientes, fase 1: mayoristas (14-12-2026).
-- Plan: artefacto «cuenta-corriente-clientes» de la épica de Traycer.
--
-- - Las facturas de venta se importan de Posberry (API de Apps Externas) desde
--   el servidor: posberry_clientes_aplicar y posberry_ventas_aplicar (solo
--   service_role). Martín sigue facturando en Posberry; acá no se cargan a mano.
-- - facturas_venta: FCA/FCB/NCA/NCB/PSP… con total siempre positivo. Una NC resta.
--   Lo pendiente arranca del saldo que informa Posberry (lo cobrado allá cuenta;
--   hasta sept-2026 los cobros se cargaban ahí) menos lo aplicado acá. De contado
--   no suma. Anulada tampoco (y sus cobros aplicados quedan a cuenta, con aviso).
--   Una NC a crédito queda a favor del cliente hasta aplicarla; nc_de la ata a su factura.
-- - cobros_aplicaciones: qué facturas cancela cada cobro (espejo de gastos_pagos;
--   una NC va en negativo). Lo cobrado sin aplicar queda «a cuenta».
-- - cobros_registrar_y_aplicar / cobros_aplicar / cobros_quitar_aplicacion.
-- - v_facturas_venta y v_clientes_cc: pendiente, a cuenta, saldo y antigüedad.
-- - Permiso nuevo clientes.ver_cc (Martín): ver saldos sin registrar cobros.
-- Solo agrega: se puede aplicar antes del merge.
-- Down: docs/gastos/down/20261214100000_clientes_cuenta_corriente.sql
-- ============================================================================

-- ---------------------------------------------------------------------------- 1. permiso
insert into public.permisos_catalogo (clave, tipo, area, nombre, solo_admin) values
  ('clientes.ver_cc', 'accion', 'administracion', 'Ver la cuenta corriente de los clientes', false)
on conflict (clave) do update set tipo = excluded.tipo, area = excluded.area, nombre = excluded.nombre, solo_admin = excluded.solo_admin;

create or replace function public._clientes_cc_ver()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select _tesoreria_ver() or tiene_permiso('clientes.ver_cc');
$$;

-- ---------------------------------------------------------------------------- 2. clientes
alter table public.clientes
  add column if not exists posberry_id          uuid,
  add column if not exists codigo               text,
  add column if not exists condicion_iva        text,
  add column if not exists credito              boolean not null default false,
  add column if not exists limite_credito       numeric,
  add column if not exists es_sucursal          boolean not null default false,
  add column if not exists posberry_actualizado timestamptz;
-- En Posberry hay límites de relleno enormes: sin tope.
drop view if exists public.v_clientes_cc;
alter table public.clientes alter column limite_credito type numeric;
create unique index if not exists clientes_posberry_id_key on public.clientes (posberry_id) where posberry_id is not null;

drop policy if exists "clientes_lectura" on public.clientes;
create policy "clientes_lectura" on public.clientes for select to authenticated
  using ((select es_admin()) or (select _clientes_cc_ver()));
-- Quien ve la cuenta corriente ve también los cobros de cada cliente (sin registrarlos).
drop policy if exists "cobros_lectura" on public.cobros;
create policy "cobros_lectura" on public.cobros for select to authenticated
  using ((select es_admin()) or (select _clientes_cc_ver()));

-- ---------------------------------------------------------------------------- 3. facturas de venta
create table if not exists public.facturas_venta (
  id                   uuid primary key default gen_random_uuid(),
  posberry_id          uuid,
  cliente_id           uuid not null references public.clientes(id),
  tipo                 text not null check (tipo ~ '^[A-Z]{2,4}$'),
  es_nc                boolean generated always as (tipo like 'NC%') stored,
  punto_venta          integer,
  numero               bigint,
  cae                  text,
  fecha                date not null,
  fecha_hora           timestamptz,
  neto                 numeric(14, 2),
  impuestos            numeric(14, 2),
  total                numeric(14, 2) not null check (total >= 0),
  contado              boolean not null default false,
  anulada              boolean not null default false,
  anulada_en           timestamptz,
  nc_ref_tipo          text,
  nc_ref_numero        bigint,
  nc_de                uuid references public.facturas_venta(id),
  saldo_posberry       numeric(14, 2),
  origen               text not null default 'posberry' check (origen in ('posberry', 'manual')),
  aviso                text,
  posberry_actualizado timestamptz,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now()
);
create unique index if not exists facturas_venta_posberry_key on public.facturas_venta (posberry_id) where posberry_id is not null;
create index if not exists facturas_venta_cliente_idx on public.facturas_venta (cliente_id, fecha);
create index if not exists facturas_venta_fecha_idx on public.facturas_venta (fecha desc);
create index if not exists facturas_venta_comprobante_idx on public.facturas_venta (tipo, punto_venta, numero);
create index if not exists facturas_venta_nc_de_idx on public.facturas_venta (nc_de) where nc_de is not null;

alter table public.facturas_venta enable row level security;
drop policy if exists "facturas_venta_lectura" on public.facturas_venta;
create policy "facturas_venta_lectura" on public.facturas_venta for select to authenticated
  using ((select es_admin()) or (select _clientes_cc_ver()));

-- ---------------------------------------------------------------------------- 4. aplicaciones
create table if not exists public.cobros_aplicaciones (
  id          uuid primary key default gen_random_uuid(),
  cobro_id    uuid not null references public.cobros(id),
  factura_id  uuid not null references public.facturas_venta(id),
  monto       numeric(14, 2) not null check (monto <> 0),
  creado_por  uuid default auth.uid(),
  created_at  timestamptz not null default now(),
  unique (cobro_id, factura_id)
);
create index if not exists cobros_aplicaciones_factura_idx on public.cobros_aplicaciones (factura_id);

alter table public.cobros_aplicaciones enable row level security;
drop policy if exists "cobros_aplicaciones_lectura" on public.cobros_aplicaciones;
create policy "cobros_aplicaciones_lectura" on public.cobros_aplicaciones for select to authenticated
  using ((select es_admin()) or (select _clientes_cc_ver()));

drop trigger if exists cobros_aplicaciones_historial on public.cobros_aplicaciones;
create trigger cobros_aplicaciones_historial after insert or update or delete on public.cobros_aplicaciones
  for each row execute function public.historial_registrar();

-- ---------------------------------------------------------------------------- 5. registro de importaciones
create table if not exists public.posberry_sync (
  id         uuid primary key default gen_random_uuid(),
  recurso    text not null check (recurso in ('clientes', 'ventas')),
  hasta      timestamptz,
  filas      integer not null default 0,
  ok         boolean not null,
  error      text,
  origen     text,
  creado_en  timestamptz not null default now()
);
-- Importación completa que se cortó por tiempo: sigue desde cursor_id (QA 15-12).
alter table public.posberry_sync
  add column if not exists cursor_id text,
  add column if not exists completa_en_curso boolean not null default false,
  add column if not exists parcial boolean not null default false;
create index if not exists posberry_sync_recurso_idx on public.posberry_sync (recurso, creado_en desc);

alter table public.posberry_sync enable row level security;
drop policy if exists "posberry_sync_lectura" on public.posberry_sync;
create policy "posberry_sync_lectura" on public.posberry_sync for select to authenticated
  using ((select es_admin()) or (select _clientes_cc_ver()));

-- ---------------------------------------------------------------------------- 6. saldo de cada factura
-- Lo pendiente de una factura (positivo) o de una NC (negativo, lo que queda a favor).
-- Arranca del saldo que informa Posberry (lo cobrado o compensado allá cuenta: hasta
-- sept-2026 los cobros se registraban en Posberry) y le resta lo aplicado acá.
create or replace function public._factura_venta_pendiente(p_id uuid)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select case
    when f.anulada or f.contado then 0
    when f.es_nc then -coalesce(f.saldo_posberry, f.total)
    else coalesce(f.saldo_posberry, f.total)
  end
  - coalesce((select sum(a.monto) from cobros_aplicaciones a join cobros c on c.id = a.cobro_id
              where a.factura_id = f.id and c.anulado_en is null), 0)
  from facturas_venta f where f.id = p_id;
$$;
revoke execute on function public._factura_venta_pendiente(uuid) from anon, authenticated, public;

drop view if exists public.v_facturas_venta;
create view public.v_facturas_venta as
select
  f.id, f.posberry_id, f.cliente_id, c.nombre as cliente, f.tipo, f.es_nc, f.punto_venta, f.numero, f.cae,
  f.fecha, f.fecha_hora, f.neto, f.impuestos, f.total, f.contado, f.anulada, f.anulada_en, f.nc_de,
  f.nc_ref_tipo, f.nc_ref_numero, f.saldo_posberry, f.origen, f.aviso,
  case when f.anulada or f.contado then 0 else f.total - coalesce(f.saldo_posberry, f.total) end as cobrado_posberry,
  coalesce(ap.aplicado, 0) as aplicado,
  case
    when f.anulada or f.contado then 0
    when f.es_nc then -coalesce(f.saldo_posberry, f.total)
    else coalesce(f.saldo_posberry, f.total)
  end - coalesce(ap.aplicado, 0) as pendiente,
  (_hoy_ar() - f.fecha) as dias
from public.facturas_venta f
join public.clientes c on c.id = f.cliente_id
left join (
  select a.factura_id, sum(a.monto) as aplicado
  from public.cobros_aplicaciones a
  join public.cobros co on co.id = a.cobro_id and co.anulado_en is null
  group by a.factura_id
) ap on ap.factura_id = f.id
where (select es_admin()) or (select _clientes_cc_ver());

create or replace view public.v_clientes_cc as
select
  c.id, c.nombre, c.cuit, c.codigo, c.condicion_iva, c.credito, c.limite_credito, c.es_sucursal, c.activo,
  c.posberry_id is not null as de_posberry,
  coalesce(p.pendiente, 0) as pendiente,
  coalesce(k.a_cuenta, 0) as a_cuenta,
  coalesce(p.pendiente, 0) - coalesce(k.a_cuenta, 0) as saldo,
  coalesce(p.d0_15, 0) as d0_15,
  coalesce(p.d16_30, 0) as d16_30,
  coalesce(p.d31_60, 0) as d31_60,
  coalesce(p.d61, 0) as d61,
  coalesce(p.facturas_pendientes, 0) as facturas_pendientes,
  p.mas_vieja,
  p.ultima_factura,
  k.ultimo_cobro,
  coalesce(p.con_aviso, 0) as con_aviso
from public.clientes c
left join (
  select v.cliente_id,
    sum(v.pendiente) as pendiente,
    sum(v.pendiente) filter (where v.dias <= 15) as d0_15,
    sum(v.pendiente) filter (where v.dias between 16 and 30) as d16_30,
    sum(v.pendiente) filter (where v.dias between 31 and 60) as d31_60,
    sum(v.pendiente) filter (where v.dias > 60) as d61,
    count(*) filter (where v.pendiente > 0) as facturas_pendientes,
    min(v.fecha) filter (where v.pendiente > 0) as mas_vieja,
    max(v.fecha) filter (where not v.anulada) as ultima_factura,
    count(*) filter (where v.aviso is not null) as con_aviso
  from public.v_facturas_venta v
  group by v.cliente_id
) p on p.cliente_id = c.id
left join (
  select co.cliente_id,
    sum(co.importe - coalesce(a.aplicado, 0)) as a_cuenta,
    max(co.fecha) as ultimo_cobro
  from public.cobros co
  left join (select cobro_id, sum(monto) as aplicado from public.cobros_aplicaciones group by cobro_id) a on a.cobro_id = co.id
  where co.anulado_en is null
  group by co.cliente_id
) k on k.cliente_id = c.id
where (select es_admin()) or (select _clientes_cc_ver());

-- ---------------------------------------------------------------------------- 7. importación (solo servidor)
-- p_filas: [{posberry_id, codigo, razon_social, nombre_fantasia, cuit, condicion_iva, credito, limite_credito, activo, actualizado}]
create or replace function public.posberry_clientes_aplicar(p_filas jsonb)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  r        record;
  v_id     uuid;
  v_nombre text;
  v_cuit   text;
  v_nuevos int := 0;
  v_cambia int := 0;
begin
  perform set_config('app.sin_historial', 'on', true);
  for r in
    select x->>'posberry_id' as pid, nullif(btrim(x->>'codigo'), '') as codigo,
           coalesce(nullif(btrim(x->>'razon_social'), ''), nullif(btrim(x->>'nombre_fantasia'), ''), 'Cliente ' || coalesce(nullif(btrim(x->>'codigo'), ''), left(x->>'posberry_id', 8))) as nombre,
           nullif(btrim(x->>'cuit'), '') as cuit, nullif(btrim(x->>'condicion_iva'), '') as condicion_iva,
           coalesce((x->>'credito')::boolean, false) as credito, nullif(x->>'limite_credito', '')::numeric as limite,
           coalesce((x->>'activo')::boolean, true) as activo, nullif(x->>'actualizado', '')::timestamptz as actualizado
    from jsonb_array_elements(coalesce(p_filas, '[]'::jsonb)) x
  loop
    v_cuit := _cuit_normalizar(r.cuit);
    select id into v_id from clientes where posberry_id = r.pid::uuid;
    if not found and v_cuit is not null and r.activo then
      -- Un cliente que ya existía en YA! (Cobros G7) se une por CUIT, si hay uno solo y el de
      -- Posberry está activo (un duplicado viejo e inactivo no lo desactiva).
      select min(id::text)::uuid into v_id from clientes
      where posberry_id is null and _cuit_normalizar(cuit) = v_cuit
      having count(*) = 1;
    end if;
    -- El CUIT es único entre los activos. En Posberry hay CUIT repetidos (genéricos o
    -- de relleno): si ya lo tiene otro cliente, este queda sin CUIT.
    if v_cuit is not null and r.activo
       and exists (select 1 from clientes where activo and _cuit_normalizar(cuit) = v_cuit and id is distinct from v_id) then
      r.cuit := null;
    end if;
    -- El nombre es único entre los activos: si choca con otro, va con el código.
    v_nombre := r.nombre;
    if r.activo and exists (select 1 from clientes where activo and lower(btrim(nombre)) = lower(v_nombre) and id is distinct from v_id) then
      v_nombre := v_nombre || ' (' || coalesce(r.codigo, left(r.pid, 8)) || ')';
    end if;
    if v_id is null then
      insert into clientes (nombre, cuit, activo, posberry_id, codigo, condicion_iva, credito, limite_credito, es_sucursal, posberry_actualizado)
      values (v_nombre, r.cuit, r.activo, r.pid::uuid, r.codigo, r.condicion_iva, r.credito, r.limite,
              v_nombre ilike 'Suc.%' or v_nombre ilike 'Facultad%', r.actualizado)
      on conflict (posberry_id) where posberry_id is not null do nothing;
      if found then v_nuevos := v_nuevos + 1; end if;
    else
      update clientes set
        nombre = v_nombre, cuit = coalesce(r.cuit, cuit), activo = r.activo, posberry_id = r.pid::uuid, codigo = r.codigo,
        condicion_iva = r.condicion_iva, credito = r.credito, limite_credito = r.limite,
        es_sucursal = v_nombre ilike 'Suc.%' or v_nombre ilike 'Facultad%', posberry_actualizado = r.actualizado,
        updated_at = now()
      where id = v_id
        and (nombre, cuit, activo, posberry_id, codigo, condicion_iva, credito, limite_credito)
            is distinct from (v_nombre, coalesce(r.cuit, cuit), r.activo, r.pid::uuid, r.codigo, r.condicion_iva, r.credito, r.limite);
      if found then v_cambia := v_cambia + 1; end if;
    end if;
    v_id := null;
  end loop;
  return jsonb_build_object('nuevos', v_nuevos, 'actualizados', v_cambia);
end $$;

-- p_filas: [{posberry_id, cliente_posberry_id, tipo, punto_venta, numero, cae, fecha_hora, neto, impuestos, total,
--            contado, anulada, anulada_en, nc_ref_tipo, nc_ref_numero, saldo_posberry, actualizado}]
-- Devuelve los clientes de Posberry que no están (para traerlos y reintentar).
create or replace function public.posberry_ventas_aplicar(p_filas jsonb)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  r          record;
  v_cliente  uuid;
  v_fac      facturas_venta%rowtype;
  v_existe   boolean;
  v_nuevas   int := 0;
  v_cambian  int := 0;
  v_faltan   text[] := '{}';
  v_fecha    date;
begin
  for r in
    select x->>'posberry_id' as pid, x->>'cliente_posberry_id' as cpid, upper(btrim(x->>'tipo')) as tipo,
           nullif(x->>'punto_venta', '')::int as pv, nullif(x->>'numero', '')::bigint as numero, nullif(btrim(x->>'cae'), '') as cae,
           (x->>'fecha_hora')::timestamptz as fecha_hora, nullif(x->>'neto', '')::numeric as neto, nullif(x->>'impuestos', '')::numeric as impuestos,
           abs(coalesce(nullif(x->>'total', '')::numeric, 0)) as total, coalesce((x->>'contado')::boolean, false) as contado,
           coalesce((x->>'anulada')::boolean, false) as anulada, nullif(x->>'anulada_en', '')::timestamptz as anulada_en,
           nullif(upper(btrim(x->>'nc_ref_tipo')), '') as nc_ref_tipo, nullif(x->>'nc_ref_numero', '')::bigint as nc_ref_numero,
           nullif(x->>'saldo_posberry', '')::numeric as saldo, nullif(x->>'actualizado', '')::timestamptz as actualizado
    from jsonb_array_elements(coalesce(p_filas, '[]'::jsonb)) x
  loop
    if r.fecha_hora is null then
      continue;  -- sin fecha: no frena la tanda (el servidor ya usa la de modificación)
    end if;
    select id into v_cliente from clientes where posberry_id = r.cpid::uuid;
    if not found then
      if not r.cpid = any(v_faltan) then v_faltan := v_faltan || r.cpid; end if;
      continue;
    end if;
    v_fecha := (r.fecha_hora at time zone 'America/Argentina/Buenos_Aires')::date;
    select * into v_fac from facturas_venta where posberry_id = r.pid::uuid;
    v_existe := found;
    if not v_existe then
      insert into facturas_venta (posberry_id, cliente_id, tipo, punto_venta, numero, cae, fecha, fecha_hora, neto, impuestos, total,
                                  contado, anulada, anulada_en, nc_ref_tipo, nc_ref_numero, saldo_posberry, posberry_actualizado)
      values (r.pid::uuid, v_cliente, r.tipo, r.pv, r.numero, r.cae, v_fecha, r.fecha_hora, r.neto, r.impuestos, r.total,
              r.contado, r.anulada, r.anulada_en, r.nc_ref_tipo, r.nc_ref_numero, r.saldo, r.actualizado)
      -- Dos importaciones a la vez (cron y pantalla): la segunda no choca.
      on conflict (posberry_id) where posberry_id is not null do nothing;
      if found then v_nuevas := v_nuevas + 1; end if;
    else
      update facturas_venta set
        cliente_id = v_cliente, tipo = r.tipo, punto_venta = r.pv, numero = r.numero, cae = r.cae, fecha = v_fecha,
        fecha_hora = r.fecha_hora, neto = r.neto, impuestos = r.impuestos, total = r.total, contado = r.contado,
        anulada = r.anulada, anulada_en = r.anulada_en, nc_ref_tipo = r.nc_ref_tipo, nc_ref_numero = r.nc_ref_numero,
        saldo_posberry = r.saldo, posberry_actualizado = r.actualizado, updated_at = now()
      where id = v_fac.id;
      v_cambian := v_cambian + 1;
      -- Anulada o con otro cliente o total en Posberry: los cobros aplicados quedan a cuenta, con aviso.
      if (r.anulada and not v_fac.anulada) or v_cliente <> v_fac.cliente_id
         or (r.total < v_fac.total and exists (select 1 from cobros_aplicaciones where factura_id = v_fac.id)) then
        if exists (select 1 from cobros_aplicaciones where factura_id = v_fac.id) then
          delete from cobros_aplicaciones where factura_id = v_fac.id;
          update facturas_venta set aviso = case
              when r.anulada and not v_fac.anulada then 'Se anuló en Posberry'
              when v_cliente <> v_fac.cliente_id then 'Cambió de cliente en Posberry'
              else 'Cambió el total en Posberry' end
            || ' el ' || to_char(_hoy_ar(), 'DD/MM') || ': lo que tenía aplicado quedó a cuenta del cliente.'
          where id = v_fac.id;
        end if;
      end if;
      -- Posberry la da por cobrada (bajó su saldo) y acá ya tiene un cobro aplicado:
      -- se cargó en los dos lados. Queda con lo pendiente en negativo y un aviso.
      if not r.tipo like 'NC%' and not r.anulada and not r.contado
         and coalesce(r.saldo, r.total) < (select coalesce(sum(a.monto), 0) from cobros_aplicaciones a join cobros c on c.id = a.cobro_id
                                          where a.factura_id = v_fac.id and c.anulado_en is null) - 0.005 then
        update facturas_venta set aviso = 'Posberry la da por cobrada y acá también tiene un cobro aplicado: revisá si el cobro se cargó en los dos lados.'
        where id = v_fac.id;
      end if;
    end if;
  end loop;

  -- Las NC con su factura (puede llegar después que la NC).
  update facturas_venta n set nc_de = f.id
  from facturas_venta f
  where n.es_nc and n.nc_de is null and n.nc_ref_numero is not null
    and f.tipo = n.nc_ref_tipo and f.numero = n.nc_ref_numero and f.punto_venta is not distinct from n.punto_venta
    and f.cliente_id = n.cliente_id;

  return jsonb_build_object('nuevas', v_nuevas, 'actualizadas', v_cambian, 'clientes_faltantes', to_jsonb(v_faltan));
end $$;

drop function if exists public.posberry_sync_registrar(text, timestamptz, int, boolean, text, text);
create or replace function public.posberry_sync_registrar(p_recurso text, p_hasta timestamptz, p_filas int, p_ok boolean, p_error text, p_origen text,
  p_cursor_id text default null, p_completa_en_curso boolean default false, p_parcial boolean default false)
returns void
language sql
volatile
security definer
set search_path = public
as $$
  insert into posberry_sync (recurso, hasta, filas, ok, error, origen, cursor_id, completa_en_curso, parcial)
  values (p_recurso, p_hasta, p_filas, p_ok, left(p_error, 500), p_origen, p_cursor_id, coalesce(p_completa_en_curso, false), coalesce(p_parcial, false));
$$;

-- ---------------------------------------------------------------------------- 8. aplicar cobros
-- p_aplicaciones: [{factura_id, monto}] (una NC en negativo). Lo que no se aplica queda a cuenta.
create or replace function public._cobros_aplicar(p_cobro uuid, p_aplicaciones jsonb)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_cobro  cobros%rowtype;
  v_fac    facturas_venta%rowtype;
  v_monto  numeric;
  v_pend   numeric;
  v_total  numeric;
  r        record;
begin
  if p_aplicaciones is null or jsonb_typeof(p_aplicaciones) <> 'array' or jsonb_array_length(p_aplicaciones) = 0 then
    return;
  end if;
  select * into v_cobro from cobros where id = p_cobro for update;
  if not found or v_cobro.anulado_en is not null then
    raise exception 'El cobro no existe o está anulado.';
  end if;
  for r in select x from jsonb_array_elements(p_aplicaciones) x loop
    v_monto := round(coalesce(nullif(r.x->>'monto', '')::numeric, 0), 2);
    if v_monto = 0 then continue; end if;
    select * into v_fac from facturas_venta where id = nullif(r.x->>'factura_id', '')::uuid for update;
    if not found then
      raise exception 'Una de las facturas elegidas ya no existe. Recargá la página.';
    end if;
    if v_fac.cliente_id <> v_cobro.cliente_id then
      raise exception 'La factura % es de otro cliente.', v_fac.tipo || ' ' || coalesce(v_fac.numero::text, '');
    end if;
    if v_fac.anulada or v_fac.contado then
      raise exception 'La factura % % no tiene nada pendiente (está anulada o fue de contado).', v_fac.tipo, coalesce(v_fac.numero::text, '');
    end if;
    if (v_fac.es_nc and v_monto > 0) or (not v_fac.es_nc and v_monto < 0) then
      raise exception 'El importe aplicado a % % tiene el signo al revés.', v_fac.tipo, coalesce(v_fac.numero::text, '');
    end if;
    v_pend := _factura_venta_pendiente(v_fac.id);
    if abs(v_monto) > abs(v_pend) + 0.005 or sign(v_pend) <> sign(v_monto) then
      raise exception 'A % % le quedan %: no se le puede aplicar %.', v_fac.tipo, coalesce(v_fac.numero::text, ''),
        _compras_pesos_txt(abs(v_pend)), _compras_pesos_txt(abs(v_monto));
    end if;
    insert into cobros_aplicaciones (cobro_id, factura_id, monto) values (p_cobro, v_fac.id, v_monto)
    on conflict (cobro_id, factura_id) do update set monto = cobros_aplicaciones.monto + excluded.monto;
    if v_fac.aviso is not null then
      update facturas_venta set aviso = null where id = v_fac.id;
    end if;
  end loop;
  delete from cobros_aplicaciones where cobro_id = p_cobro and monto = 0;
  select coalesce(sum(monto), 0) into v_total from cobros_aplicaciones where cobro_id = p_cobro;
  if v_total > v_cobro.importe + 0.005 then
    raise exception 'Lo que se aplica (%) supera lo cobrado (%).', _compras_pesos_txt(v_total), _compras_pesos_txt(v_cobro.importe);
  end if;
  if v_total < 0 then
    raise exception 'Una nota de crédito se aplica junto con una factura del mismo cliente.';
  end if;
end $$;
revoke execute on function public._cobros_aplicar(uuid, jsonb) from anon, authenticated, public;

create or replace function public.cobros_registrar_y_aplicar(p_cobro jsonb, p_cheques jsonb default '[]'::jsonb, p_aplicaciones jsonb default '[]'::jsonb)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_id uuid;
begin
  v_id := cobros_registrar(p_cobro, p_cheques);
  perform _cobros_aplicar(v_id, p_aplicaciones);
  return v_id;
end $$;

-- Aplicar lo que quedó a cuenta de un cobro ya registrado.
create or replace function public.cobros_aplicar(p_cobro uuid, p_aplicaciones jsonb)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para aplicar cobros.';
  end if;
  perform _cobros_aplicar(p_cobro, p_aplicaciones);
end $$;

-- Sacar una aplicación mal hecha: lo aplicado vuelve a quedar a cuenta.
create or replace function public.cobros_quitar_aplicacion(p_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para cambiar cobros.';
  end if;
  delete from cobros_aplicaciones where id = p_id;
  if not found then
    raise exception 'Esa aplicación ya no existe. Recargá la página.';
  end if;
end $$;

-- ---------------------------------------------------------------------------- 9. permisos de ejecución
revoke execute on function public.posberry_clientes_aplicar(jsonb) from anon, authenticated, public;
revoke execute on function public.posberry_ventas_aplicar(jsonb) from anon, authenticated, public;
revoke execute on function public.posberry_sync_registrar(text, timestamptz, int, boolean, text, text, text, boolean, boolean) from anon, authenticated, public;
grant execute on function public.posberry_clientes_aplicar(jsonb) to service_role;
grant execute on function public.posberry_ventas_aplicar(jsonb) to service_role;
grant execute on function public.posberry_sync_registrar(text, timestamptz, int, boolean, text, text, text, boolean, boolean) to service_role;
grant execute on function public.cobros_registrar_y_aplicar(jsonb, jsonb, jsonb) to authenticated;
grant execute on function public.cobros_aplicar(uuid, jsonb) to authenticated;
grant execute on function public.cobros_quitar_aplicacion(uuid) to authenticated;
grant execute on function public._clientes_cc_ver() to authenticated;
grant select on public.v_facturas_venta, public.v_clientes_cc to authenticated;
