-- ============================================================================
-- Gastos G2 (2026-12-08): unidades, razones sociales, proveedores, clientes,
-- historial de cambios y permisos nuevos. Épica Gastos y pagos.
--
-- - razones_sociales: nombre, CUIT y condición frente al IVA. Las carga Ceci en
--   Parámetros › Unidades (Nico pidió que sea configurable).
-- - locales_config pasa a ser la lista de unidades: tipo (local, fábrica,
--   depósito, churrería, administración) y razón social. Se suman YA! DEPOSITO
--   y ADMINISTRACION. Solo las de tipo local son sucursales (Usuarios filtra por
--   tipo; sucursalesDeLocales ya filtra por cuenta de local).
-- - proveedores: cuenta por defecto, plazo de pago, plazos en cuotas y «a
--   revisar» (alta rápida desde Nuevo gasto). CUIT único entre los activos.
-- - clientes: maestro simple para Registrar cobro (G7).
-- - historial_cambios: lo escribe un trigger genérico con antes y después; el
--   motivo llega por set_config('app.motivo') con _motivo().
-- - Catálogo: gastos.pagar, gastos.anular, gastos.cerrar_mes, tesoreria.ver,
--   tesoreria.gestionar y las pantallas Unidades y Clientes. Admin los tiene por
--   ser Admin (es el rol de Ceci).
-- Down: docs/gastos/down/20261208130000_gastos_maestros.sql
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. CUIT.
-- ----------------------------------------------------------------------------
create or replace function public._cuit_normalizar(p text)
returns text
language sql
immutable
as $$
  select nullif(regexp_replace(coalesce(p, ''), '\D', '', 'g'), '');
$$;

-- 11 dígitos y dígito verificador (módulo 11, pesos 5432765432).
create or replace function public._cuit_valido(p text)
returns boolean
language plpgsql
immutable
as $$
declare
  v_c text := public._cuit_normalizar(p);
  v_pesos int[] := array[5, 4, 3, 2, 7, 6, 5, 4, 3, 2];
  v_suma int := 0;
  v_dv int;
begin
  if v_c is null or length(v_c) <> 11 then return false; end if;
  for i in 1..10 loop
    v_suma := v_suma + substr(v_c, i, 1)::int * v_pesos[i];
  end loop;
  v_dv := 11 - (v_suma % 11);
  if v_dv = 11 then v_dv := 0; end if;
  return v_dv <> 10 and v_dv = substr(v_c, 11, 1)::int;
end;
$$;

-- ----------------------------------------------------------------------------
-- 2. Razones sociales.
-- ----------------------------------------------------------------------------
create table if not exists public.razones_sociales (
  id            uuid primary key default gen_random_uuid(),
  nombre        text not null,
  cuit          text,
  condicion_iva text not null default 'RI' check (condicion_iva in ('RI', 'monotributo', 'exento')),
  activo        boolean not null default true,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create unique index if not exists razones_sociales_nombre_key on public.razones_sociales (lower(btrim(nombre)));

alter table public.razones_sociales enable row level security;
drop policy if exists "razones_sociales_lectura" on public.razones_sociales;
create policy "razones_sociales_lectura" on public.razones_sociales for select to authenticated using (true);
drop policy if exists "razones_sociales_admin" on public.razones_sociales;
create policy "razones_sociales_admin" on public.razones_sociales for all to authenticated
  using ((select es_admin())) with check ((select es_admin()));

-- ----------------------------------------------------------------------------
-- 3. Unidades (locales_config).
-- ----------------------------------------------------------------------------
alter table public.locales_config
  add column if not exists tipo text not null default 'local',
  add column if not exists razon_social_id uuid references public.razones_sociales(id) on delete set null;

alter table public.locales_config drop constraint if exists locales_config_tipo_check;
alter table public.locales_config
  add constraint locales_config_tipo_check check (tipo in ('local', 'fabrica', 'deposito', 'churreria', 'administracion'));

update public.locales_config set tipo = 'fabrica' where sucursal = 'YA! FABRICA';
update public.locales_config set tipo = 'churreria' where sucursal = 'CHURROS TUBO';

insert into public.locales_config (sucursal, activo, tiene_fudo, orden, tipo)
values ('YA! DEPOSITO', true, false, 20, 'deposito'), ('ADMINISTRACION', true, false, 21, 'administracion')
on conflict (sucursal) do update set tipo = excluded.tipo;

-- ----------------------------------------------------------------------------
-- 4. Proveedores.
-- ----------------------------------------------------------------------------
alter table public.proveedores
  add column if not exists cuenta        text references public.plan_cuentas(codigo) on update cascade on delete set null,
  add column if not exists plazo_dias    integer,
  add column if not exists plazos_cuotas integer[],
  add column if not exists a_revisar     boolean not null default false;

alter table public.proveedores drop constraint if exists proveedores_plazo_dias_check;
alter table public.proveedores add constraint proveedores_plazo_dias_check check (plazo_dias is null or plazo_dias between 0 and 365);
alter table public.proveedores drop constraint if exists proveedores_plazos_cuotas_check;
alter table public.proveedores add constraint proveedores_plazos_cuotas_check
  check (plazos_cuotas is null or (cardinality(plazos_cuotas) between 1 and 12 and 0 < all(plazos_cuotas) and 366 > all(plazos_cuotas)));

create unique index if not exists proveedores_cuit_activo_key
  on public.proveedores (public._cuit_normalizar(cuit))
  where estado = 'activo' and public._cuit_normalizar(cuit) is not null;

-- CUIT único entre activos con un mensaje claro, venga de donde venga el cambio
-- (alta rápida, ficha o reactivar un archivado con proveedores_archivar).
create or replace function public._proveedores_cuit_libre()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.estado = 'activo' and public._cuit_normalizar(new.cuit) is not null
     and (tg_op = 'INSERT' or old.estado is distinct from new.estado or old.cuit is distinct from new.cuit)
     and exists (select 1 from proveedores p where p.id <> new.id and p.estado = 'activo'
                 and public._cuit_normalizar(p.cuit) = public._cuit_normalizar(new.cuit)) then
    raise exception 'Ya hay un proveedor activo con el CUIT %.', new.cuit;
  end if;
  return new;
end;
$$;
drop trigger if exists proveedores_cuit_libre on public.proveedores;
create trigger proveedores_cuit_libre before insert or update of estado, cuit on public.proveedores
  for each row execute function public._proveedores_cuit_libre();

-- Quien carga gastos puede dar de alta un proveedor desde el formulario.
create or replace function public.proveedores_alta_rapida(
  p_nombre text default null,
  p_cuit   text default null,
  p_cuenta text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_nombre text := btrim(coalesce(p_nombre, ''));
  v_cuit   text := public._cuit_normalizar(p_cuit);
  v_id     uuid;
  v_otro   record;
begin
  if not (es_admin() or tiene_permiso('pantalla:gastos') or tiene_permiso('pantalla:proveedores')) then
    raise exception 'No tenés permiso para dar de alta proveedores.';
  end if;
  if v_nombre = '' then raise exception 'Falta el nombre del proveedor.'; end if;
  if v_cuit is null then raise exception 'Falta el CUIT del proveedor.'; end if;
  if not public._cuit_valido(v_cuit) then raise exception 'El CUIT % no es válido.', p_cuit; end if;
  if exists (select 1 from proveedores where estado = 'activo' and public._cuit_normalizar(cuit) = v_cuit) then
    raise exception 'Ya hay un proveedor con el CUIT %.', p_cuit;
  end if;
  -- Mismo criterio que proveedores_guardar: un archivado con ese nombre se reactiva.
  select nombre, estado into v_otro from proveedores where lower(btrim(nombre)) = lower(v_nombre) limit 1;
  if found then
    if v_otro.estado = 'archivado' then
      raise exception 'Ya existe un proveedor llamado "%" (archivado): reactivalo en lugar de crear otro.', v_otro.nombre;
    end if;
    raise exception 'Ya existe un proveedor llamado "%".', v_otro.nombre;
  end if;
  if nullif(btrim(coalesce(p_cuenta, '')), '') is not null and not public._gastos_cuenta_valida(btrim(p_cuenta)) then
    raise exception 'La cuenta % no existe o no se puede usar para gastos.', p_cuenta;
  end if;

  insert into proveedores (nombre, cuit, cuenta, a_revisar, estado)
  values (v_nombre, substr(v_cuit, 1, 2) || '-' || substr(v_cuit, 3, 8) || '-' || substr(v_cuit, 11, 1),
          nullif(btrim(coalesce(p_cuenta, '')), ''), true, 'activo')
  returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.proveedores_alta_rapida(text, text, text) from public, anon;
grant execute on function public.proveedores_alta_rapida(text, text, text) to authenticated;

-- Ficha de proveedor: los campos nuevos (base: 20261005190000_proveedores_archivar).
create or replace function public.proveedores_guardar(p_id uuid default null, p_datos jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  c_permitidas constant text[] := array[
    'nombre', 'categoria', 'cuit', 'contacto_nombre', 'contacto_telefono', 'contacto_email', 'direccion',
    'tiempo_entrega', 'periodicidad_compra', 'financiacion', 'condiciones_pago', 'notas', 'maneja_stock',
    'local_facturacion_id', 'cuenta', 'plazo_dias', 'plazos_cuotas', 'a_revisar'];
  v_clave  text;
  v_nombre text;
  v_otro   record;
  v_local  uuid;
  v_old    proveedores%rowtype;
  v_new    proveedores%rowtype;
  v_id     uuid;
  v_cuit   text;
  v_cuenta text;
  v_plazo  integer;
  v_cuotas integer[];
begin
  if not es_admin() then
    raise exception 'No autorizado';
  end if;

  if p_datos is null or jsonb_typeof(p_datos) <> 'object' then
    raise exception 'Los datos del proveedor vienen mal armados. Recargá la página.';
  end if;
  for v_clave in select jsonb_object_keys(p_datos) loop
    if not v_clave = any (c_permitidas) then
      raise exception 'Campo no permitido: %', v_clave;
    end if;
  end loop;

  if p_datos ? 'maneja_stock' and jsonb_typeof(p_datos->'maneja_stock') <> 'boolean' then
    raise exception '"Sugerir cantidades al pedir" tiene que ser sí o no.';
  end if;

  -- Nombre: obligatorio en el alta y si viene; único sin mayúsculas ni espacios (E9).
  if p_id is null or p_datos ? 'nombre' then
    v_nombre := nullif(btrim(p_datos->>'nombre'), '');
    if v_nombre is null then
      raise exception 'El nombre es obligatorio.';
    end if;
    if length(v_nombre) > 120 then
      raise exception 'El nombre es demasiado largo.';
    end if;
    select nombre, estado into v_otro from proveedores
    where lower(btrim(nombre)) = lower(v_nombre) and id is distinct from p_id
    limit 1;
    if found then
      if v_otro.estado = 'archivado' then
        raise exception 'Ya existe un proveedor llamado "%" (archivado): reactivalo en lugar de crear otro.', v_otro.nombre;
      end if;
      raise exception 'Ya existe un proveedor llamado "%".', v_otro.nombre;
    end if;
  end if;

  -- Gastos y pagos G2: CUIT único entre activos, cuenta por defecto y plazos.
  if p_datos ? 'cuit' then
    v_cuit := public._cuit_normalizar(p_datos->>'cuit');
    if v_cuit is not null and exists (select 1 from proveedores
        where estado = 'activo' and public._cuit_normalizar(cuit) = v_cuit and id is distinct from p_id) then
      raise exception 'Ya hay un proveedor con el CUIT %.', btrim(p_datos->>'cuit');
    end if;
  end if;
  if p_datos ? 'a_revisar' and jsonb_typeof(p_datos->'a_revisar') <> 'boolean' then
    raise exception '"A revisar" tiene que ser sí o no.';
  end if;
  if p_datos ? 'cuenta' then
    v_cuenta := nullif(btrim(coalesce(p_datos->>'cuenta', '')), '');
    if v_cuenta is not null and not public._gastos_cuenta_valida(v_cuenta) then
      raise exception 'La cuenta % no existe o no se puede usar para gastos.', v_cuenta;
    end if;
  end if;
  if p_datos ? 'plazo_dias' then
    if jsonb_typeof(p_datos->'plazo_dias') not in ('number', 'null') then
      raise exception 'El plazo de pago tiene que ser una cantidad de días.';
    end if;
    v_plazo := (p_datos->>'plazo_dias')::integer;
    if v_plazo is not null and v_plazo not between 0 and 365 then
      raise exception 'El plazo de pago tiene que estar entre 0 y 365 días.';
    end if;
  end if;
  if p_datos ? 'plazos_cuotas' then
    if jsonb_typeof(p_datos->'plazos_cuotas') = 'null' or p_datos->'plazos_cuotas' = '[]'::jsonb then
      v_cuotas := null;
    elsif jsonb_typeof(p_datos->'plazos_cuotas') <> 'array' then
      raise exception 'Los plazos en cuotas vienen mal armados. Recargá la página.';
    else
      select array_agg(x::integer order by x::integer) into v_cuotas from jsonb_array_elements_text(p_datos->'plazos_cuotas') x;
      if cardinality(v_cuotas) > 12 or not (0 < all(v_cuotas) and 366 > all(v_cuotas)) then
        raise exception 'Cada plazo tiene que estar entre 1 y 365 días, y hasta 12 cuotas.';
      end if;
    end if;
  end if;

  if p_datos ? 'local_facturacion_id' then
    v_local := nullif(p_datos->>'local_facturacion_id', '')::uuid;
    if v_local is not null and not exists (select 1 from locales_facturacion where id = v_local) then
      raise exception 'Ese local de facturación no existe. Recargá la página.';
    end if;
  end if;

  -- Alta
  if p_id is null then
    insert into proveedores (
      nombre, categoria, cuit, contacto_nombre, contacto_telefono, contacto_email, direccion,
      tiempo_entrega, periodicidad_compra, financiacion, condiciones_pago, notas, maneja_stock,
      local_facturacion_id, cuenta, plazo_dias, plazos_cuotas, a_revisar, estado)
    values (
      v_nombre,
      nullif(btrim(p_datos->>'categoria'), ''),
      nullif(btrim(p_datos->>'cuit'), ''),
      nullif(btrim(p_datos->>'contacto_nombre'), ''),
      nullif(btrim(p_datos->>'contacto_telefono'), ''),
      nullif(btrim(p_datos->>'contacto_email'), ''),
      nullif(btrim(p_datos->>'direccion'), ''),
      nullif(btrim(p_datos->>'tiempo_entrega'), ''),
      nullif(btrim(p_datos->>'periodicidad_compra'), ''),
      nullif(btrim(p_datos->>'financiacion'), ''),
      nullif(btrim(p_datos->>'condiciones_pago'), ''),
      nullif(btrim(p_datos->>'notas'), ''),
      coalesce((p_datos->>'maneja_stock')::boolean, false),
      v_local,
      v_cuenta,
      v_plazo,
      v_cuotas,
      coalesce((p_datos->>'a_revisar')::boolean, false),
      'activo')
    returning id into v_id;
    return jsonb_build_object('id', v_id, 'cambios', true);
  end if;

  -- Edición: solo las claves presentes. Editar un archivado está permitido.
  select * into v_old from proveedores where id = p_id for no key update;
  if not found then
    raise exception 'No encontramos el proveedor. Recargá la página.';
  end if;
  v_new := v_old;
  if p_datos ? 'nombre'               then v_new.nombre := v_nombre; end if;
  if p_datos ? 'categoria'            then v_new.categoria := nullif(btrim(p_datos->>'categoria'), ''); end if;
  if p_datos ? 'cuit'                 then v_new.cuit := nullif(btrim(p_datos->>'cuit'), ''); end if;
  if p_datos ? 'contacto_nombre'      then v_new.contacto_nombre := nullif(btrim(p_datos->>'contacto_nombre'), ''); end if;
  if p_datos ? 'contacto_telefono'    then v_new.contacto_telefono := nullif(btrim(p_datos->>'contacto_telefono'), ''); end if;
  if p_datos ? 'contacto_email'       then v_new.contacto_email := nullif(btrim(p_datos->>'contacto_email'), ''); end if;
  if p_datos ? 'direccion'            then v_new.direccion := nullif(btrim(p_datos->>'direccion'), ''); end if;
  if p_datos ? 'tiempo_entrega'       then v_new.tiempo_entrega := nullif(btrim(p_datos->>'tiempo_entrega'), ''); end if;
  if p_datos ? 'periodicidad_compra'  then v_new.periodicidad_compra := nullif(btrim(p_datos->>'periodicidad_compra'), ''); end if;
  if p_datos ? 'financiacion'         then v_new.financiacion := nullif(btrim(p_datos->>'financiacion'), ''); end if;
  if p_datos ? 'condiciones_pago'     then v_new.condiciones_pago := nullif(btrim(p_datos->>'condiciones_pago'), ''); end if;
  if p_datos ? 'notas'                then v_new.notas := nullif(btrim(p_datos->>'notas'), ''); end if;
  if p_datos ? 'maneja_stock'         then v_new.maneja_stock := (p_datos->>'maneja_stock')::boolean; end if;
  if p_datos ? 'local_facturacion_id' then v_new.local_facturacion_id := v_local; end if;
  if p_datos ? 'cuenta'               then v_new.cuenta := v_cuenta; end if;
  if p_datos ? 'plazo_dias'           then v_new.plazo_dias := v_plazo; end if;
  if p_datos ? 'plazos_cuotas'        then v_new.plazos_cuotas := v_cuotas; end if;
  if p_datos ? 'a_revisar'            then v_new.a_revisar := (p_datos->>'a_revisar')::boolean; end if;

  if v_new is not distinct from v_old then
    return jsonb_build_object('id', p_id, 'cambios', false);
  end if;

  update proveedores set
    nombre               = v_new.nombre,
    categoria            = v_new.categoria,
    cuit                 = v_new.cuit,
    contacto_nombre      = v_new.contacto_nombre,
    contacto_telefono    = v_new.contacto_telefono,
    contacto_email       = v_new.contacto_email,
    direccion            = v_new.direccion,
    tiempo_entrega       = v_new.tiempo_entrega,
    periodicidad_compra  = v_new.periodicidad_compra,
    financiacion         = v_new.financiacion,
    condiciones_pago     = v_new.condiciones_pago,
    notas                = v_new.notas,
    maneja_stock         = v_new.maneja_stock,
    local_facturacion_id = v_new.local_facturacion_id,
    cuenta               = v_new.cuenta,
    plazo_dias           = v_new.plazo_dias,
    plazos_cuotas        = v_new.plazos_cuotas,
    a_revisar            = v_new.a_revisar,
    updated_at           = now()
  where id = p_id;

  return jsonb_build_object('id', p_id, 'cambios', true);
end;
$$;


-- ----------------------------------------------------------------------------
-- 5. Clientes.
-- ----------------------------------------------------------------------------
create table if not exists public.clientes (
  id         uuid primary key default gen_random_uuid(),
  nombre     text not null,
  cuit       text,
  activo     boolean not null default true,
  a_revisar  boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists clientes_nombre_activo_key on public.clientes (lower(btrim(nombre))) where activo;
create unique index if not exists clientes_cuit_activo_key
  on public.clientes (public._cuit_normalizar(cuit)) where activo and public._cuit_normalizar(cuit) is not null;

alter table public.clientes enable row level security;
drop policy if exists "clientes_lectura" on public.clientes;
create policy "clientes_lectura" on public.clientes for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('tesoreria.ver')));
drop policy if exists "clientes_escritura" on public.clientes;
create policy "clientes_escritura" on public.clientes for all to authenticated
  using ((select es_admin()) or (select tiene_permiso('tesoreria.gestionar')))
  with check ((select es_admin()) or (select tiene_permiso('tesoreria.gestionar')));

create or replace function public.clientes_alta_rapida(p_nombre text default null, p_cuit text default null)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_nombre text := btrim(coalesce(p_nombre, ''));
  v_cuit   text := public._cuit_normalizar(p_cuit);
  v_id     uuid;
begin
  if not (es_admin() or tiene_permiso('tesoreria.gestionar')) then
    raise exception 'No tenés permiso para dar de alta clientes.';
  end if;
  if v_nombre = '' then raise exception 'Falta el nombre del cliente.'; end if;
  if v_cuit is not null and not public._cuit_valido(v_cuit) then raise exception 'El CUIT % no es válido.', p_cuit; end if;
  if exists (select 1 from clientes where activo and lower(btrim(nombre)) = lower(v_nombre)) then
    raise exception 'Ya hay un cliente que se llama %.', v_nombre;
  end if;
  if v_cuit is not null and exists (select 1 from clientes where activo and public._cuit_normalizar(cuit) = v_cuit) then
    raise exception 'Ya hay un cliente con el CUIT %.', p_cuit;
  end if;

  insert into clientes (nombre, cuit, a_revisar)
  values (v_nombre, case when v_cuit is null then null
                         else substr(v_cuit, 1, 2) || '-' || substr(v_cuit, 3, 8) || '-' || substr(v_cuit, 11, 1) end, true)
  returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.clientes_alta_rapida(text, text) from public, anon;
grant execute on function public.clientes_alta_rapida(text, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 6. Historial de cambios.
-- ----------------------------------------------------------------------------
create table if not exists public.historial_cambios (
  id          bigint generated always as identity primary key,
  tabla       text not null,
  registro_id text not null,
  accion      text not null check (accion in ('alta', 'edicion', 'anulacion', 'estado', 'baja')),
  antes       jsonb,
  despues     jsonb,
  motivo      text,
  usuario     uuid default auth.uid(),
  en          timestamptz not null default now()
);
create index if not exists historial_cambios_registro_idx on public.historial_cambios (tabla, registro_id, en desc);

alter table public.historial_cambios enable row level security;
drop policy if exists "historial_cambios_lectura" on public.historial_cambios;
create policy "historial_cambios_lectura" on public.historial_cambios for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')) or (select tiene_permiso('tesoreria.ver')));

-- El motivo de la operación en curso (lo lee el trigger). Dura lo que la transacción.
create or replace function public._motivo(p text)
returns void
language sql
as $$
  select set_config('app.motivo', coalesce(btrim(p), ''), true);
$$;

-- Columnas que cambian solas y no son un cambio de nadie.
create or replace function public.historial_registrar()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ruido   text[] := array['updated_at', 'created_at', 'fudo_sincronizado_en'];
  v_antes   jsonb;
  v_despues jsonb;
  v_viejo   jsonb;
  v_nuevo   jsonb;
  v_clave   text;
  v_accion  text;
  v_motivo  text := nullif(current_setting('app.motivo', true), '');
begin
  if tg_op = 'INSERT' then
    v_nuevo := to_jsonb(new) - v_ruido;
    insert into historial_cambios (tabla, registro_id, accion, despues, motivo)
    values (tg_table_name, v_nuevo->>'id', 'alta', v_nuevo, v_motivo);
    return new;
  elsif tg_op = 'DELETE' then
    v_viejo := to_jsonb(old) - v_ruido;
    insert into historial_cambios (tabla, registro_id, accion, antes, motivo)
    values (tg_table_name, v_viejo->>'id', 'baja', v_viejo, v_motivo);
    return old;
  end if;

  v_viejo := to_jsonb(old) - v_ruido;
  v_nuevo := to_jsonb(new) - v_ruido;
  v_antes := '{}'::jsonb;
  v_despues := '{}'::jsonb;
  for v_clave in select jsonb_object_keys(v_nuevo) loop
    if (v_viejo->v_clave) is distinct from (v_nuevo->v_clave) then
      v_antes := v_antes || jsonb_build_object(v_clave, v_viejo->v_clave);
      v_despues := v_despues || jsonb_build_object(v_clave, v_nuevo->v_clave);
    end if;
  end loop;
  if v_despues = '{}'::jsonb then return new; end if;

  v_accion := case
    when v_despues ? 'anulado_en' and (v_nuevo->>'anulado_en') is not null then 'anulacion'
    when (select count(*) from jsonb_object_keys(v_despues)) = 1 and v_despues ? 'estado' then 'estado'
    else 'edicion'
  end;
  insert into historial_cambios (tabla, registro_id, accion, antes, despues, motivo)
  values (tg_table_name, v_nuevo->>'id', v_accion, v_antes, v_despues, v_motivo);
  return new;
end;
$$;

do $$
declare
  t text;
begin
  foreach t in array array['gastos', 'gastos_pagos', 'proveedores', 'clientes', 'razones_sociales', 'locales_config', 'cajas'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_historial', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.historial_registrar()',
                   t || '_historial', t);
  end loop;
end $$;

-- ----------------------------------------------------------------------------
-- 7. Catálogo de permisos.
-- ----------------------------------------------------------------------------
insert into public.permisos_catalogo (clave, tipo, area, nombre, solo_admin) values
  ('pantalla:unidades', 'pantalla', 'administracion', 'Unidades y razones sociales', true),
  ('pantalla:clientes', 'pantalla', 'administracion', 'Clientes', false),
  ('gastos.pagar', 'accion', 'administracion', 'Pagar gastos', false),
  ('gastos.anular', 'accion', 'administracion', 'Anular gastos y pagos', false),
  ('gastos.cerrar_mes', 'accion', 'administracion', 'Cerrar y reabrir meses', false),
  ('tesoreria.ver', 'accion', 'administracion', 'Ver cuentas, saldos, cheques y cobros', false),
  ('tesoreria.gestionar', 'accion', 'administracion', 'Registrar cobros, movimientos, ajustes y cheques', false)
on conflict (clave) do update set tipo = excluded.tipo, area = excluded.area, nombre = excluded.nombre, solo_admin = excluded.solo_admin;
