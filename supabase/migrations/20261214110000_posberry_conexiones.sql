-- ============================================================================
-- Conexiones de Posberry (14-12-2026): las claves de la API se cargan desde la
-- app (Integraciones › Conexión Posberry), igual que las de Fudo.
--
-- Posberry da las claves en Apps Externas (API Key + API Secret). Hay dos usos:
--   - 'mayorista': la cuenta del mayorista (Martín). Una sola. De acá salen las
--     facturas de venta de la cuenta corriente de clientes (20261214100000).
--   - 'local': los locales que venden con Posberry (Goya, Ituzaingó). Una por
--     local. Se van a usar en la liquidación semanal.
-- El API Secret vive cifrado en Supabase Vault; posberry_conexion_leer lo da
-- solo al servidor. POSBERRY_API_KEY/SECRET (Vercel) quedan de respaldo para el
-- mayorista mientras no haya conexión cargada acá.
-- Solo agrega. Down: docs/gastos/down/20261214110000_posberry_conexiones.sql
-- ============================================================================

create table if not exists public.posberry_conexiones (
  id               uuid primary key default gen_random_uuid(),
  uso              text not null check (uso in ('mayorista', 'local')),
  local            text references public.locales_config(sucursal) on update cascade on delete cascade,
  api_key          text not null,
  secret_id        uuid not null,
  probada_en       timestamptz,
  probada_ok       boolean,
  probada_error    text,
  actualizado_por  uuid references public.profiles(id) on delete set null,
  updated_at       timestamptz not null default now(),
  check ((uso = 'mayorista' and local is null) or (uso = 'local' and local is not null))
);
create unique index if not exists posberry_conexiones_mayorista_key on public.posberry_conexiones (uso) where uso = 'mayorista';
create unique index if not exists posberry_conexiones_local_key on public.posberry_conexiones (local) where local is not null;

alter table public.posberry_conexiones enable row level security;
drop policy if exists posberry_conexiones_admin_lee on public.posberry_conexiones;
create policy posberry_conexiones_admin_lee on public.posberry_conexiones for select using (es_admin());
revoke insert, update, delete, truncate on public.posberry_conexiones from anon, authenticated;

-- Guardar (o reemplazar) las claves. El secret nunca se devuelve, solo se pisa.
create or replace function public.posberry_conexion_guardar(
  p_uso text default null,
  p_local text default null,
  p_api_key text default null,
  p_api_secret text default null,
  p_probada_ok boolean default null,
  p_probada_error text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uso    text := btrim(p_uso);
  v_local  text := nullif(btrim(p_local), '');
  v_key    text := btrim(p_api_key);
  v_secret text := btrim(p_api_secret);
  v_fila   posberry_conexiones%rowtype;
  v_secreto uuid;
  v_id     uuid;
begin
  if not _gastos_puede_sistema() then
    raise exception 'Solo un administrador puede cargar las claves de Posberry.';
  end if;
  if v_uso not in ('mayorista', 'local') then
    raise exception 'Elegí si la conexión es del mayorista o de un local.';
  end if;
  if v_uso = 'mayorista' then
    v_local := null;
  elsif not exists (select 1 from locales_config where sucursal = v_local) then
    raise exception 'Elegí el local. Recargá la página si no aparece.';
  end if;
  if coalesce(v_key, '') = '' or coalesce(v_secret, '') = '' then
    raise exception 'Cargá el API Key y el API Secret.';
  end if;

  select * into v_fila from posberry_conexiones
  where (v_uso = 'mayorista' and uso = 'mayorista') or (v_uso = 'local' and local = v_local);
  if v_fila.id is null then
    v_secreto := vault.create_secret(v_secret, 'posberry:' || coalesce(v_local, 'mayorista') || ':' || gen_random_uuid(),
                                'API Secret de Posberry ' || coalesce('de ' || v_local, 'del mayorista'));
    insert into posberry_conexiones (uso, local, api_key, secret_id, probada_en, probada_ok, probada_error, actualizado_por)
    values (v_uso, v_local, v_key, v_secreto, case when p_probada_ok is not null then now() end, p_probada_ok, p_probada_error, auth.uid())
    returning id into v_id;
  else
    perform vault.update_secret(v_fila.secret_id, v_secret);
    update posberry_conexiones set api_key = v_key, probada_en = case when p_probada_ok is not null then now() end,
      probada_ok = p_probada_ok, probada_error = p_probada_error, actualizado_por = auth.uid(), updated_at = now()
    where id = v_fila.id;
    v_id := v_fila.id;
  end if;
  return v_id;
end;
$$;
revoke execute on function public.posberry_conexion_guardar(text, text, text, text, boolean, text) from public, anon;
grant execute on function public.posberry_conexion_guardar(text, text, text, text, boolean, text) to authenticated, service_role;

-- El par para hablar con Posberry: solo el servidor.
create or replace function public.posberry_conexion_leer(p_uso text default 'mayorista', p_local text default null)
returns table (api_key text, api_secret text)
language sql
stable
security definer
set search_path = public
as $$
  select c.api_key, s.decrypted_secret
  from posberry_conexiones c
  join vault.decrypted_secrets s on s.id = c.secret_id
  where c.uso = btrim(p_uso) and (c.uso = 'mayorista' or c.local = btrim(p_local));
$$;
revoke execute on function public.posberry_conexion_leer(text, text) from public, anon, authenticated;
grant execute on function public.posberry_conexion_leer(text, text) to service_role;

-- Dejar de usar una conexión: se borran sus claves; lo ya importado queda.
create or replace function public.posberry_conexion_desconectar(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_secret uuid;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede desconectar Posberry.';
  end if;
  delete from posberry_conexiones where id = p_id returning secret_id into v_secret;
  if v_secret is null then
    raise exception 'Esa conexión ya no existe. Recargá la página.';
  end if;
  delete from vault.secrets where id = v_secret;
end;
$$;
revoke execute on function public.posberry_conexion_desconectar(uuid) from public, anon;
grant execute on function public.posberry_conexion_desconectar(uuid) to authenticated;

-- Estado para la pantalla (sin el secret).
create or replace function public.posberry_conexiones_estado()
returns table (
  id uuid, uso text, local text, api_key_fin text, probada_en timestamptz, probada_ok boolean, probada_error text,
  updated_at timestamptz, ultimo_ok timestamptz, ultimo_error text
)
language sql
stable
set search_path = public
as $$
  select c.id, c.uso, c.local, right(c.api_key, 4), c.probada_en, c.probada_ok, c.probada_error, c.updated_at,
         case when c.uso = 'mayorista' then (select max(s.creado_en) from posberry_sync s where s.ok) end,
         case when c.uso = 'mayorista' then (select case when u.ok then null else u.error end
                                             from posberry_sync u order by u.creado_en desc limit 1) end
  from posberry_conexiones c
  where es_admin()
  order by c.uso = 'local', c.local;
$$;
revoke execute on function public.posberry_conexiones_estado() from public, anon;
grant execute on function public.posberry_conexiones_estado() to authenticated;
