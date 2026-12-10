-- G9 · Reabrir un mes por pedido.
--
-- Pedido del 10-12 (Santiago): cerrar meses es una acción que se da o se quita
-- por persona entre los Admin (el rol de Ceci); reabrir es solo del dueño
-- (Ricardo, Gerencia Directiva). Quien cierra meses no reabre: pide que lo
-- reabran, con motivo, y el dueño reabre o no.
--
--   · Acciones reservadas (permisos_catalogo.reservada): Admin NO las tiene por
--     ser Admin; se resuelven como en cualquier rol (rol_permisos + ajustes de la
--     persona). Solo se dan por persona (el único rol que puede llevar una es
--     Admin, con «Cerrar meses») y solo quien la tiene la da o la saca.
--       gastos.cerrar_mes  «Cerrar meses»   viene con el rol Admin; solo Admin.
--       gastos.reabrir_mes «Reabrir meses»  por persona; hoy, Ricardo.
--   · periodos_pedidos: pedir (quien cierra), cancelar (quien pidió),
--     responder (quien reabre). Reabrir directo también exige «Reabrir meses»
--     y da por aprobado el pedido pendiente de ese mes.
--   · Los avisos (campanita y push) los manda la app con lo que devuelven las RPC.

-- ---------------------------------------------------------------------------
-- Acciones reservadas
-- ---------------------------------------------------------------------------

alter table public.permisos_catalogo add column if not exists reservada boolean not null default false;
comment on column public.permisos_catalogo.reservada is 'G9: Admin no la tiene por ser Admin. Se da por persona y solo quien la tiene la da o la saca.';

update public.permisos_catalogo
  set nombre = 'Cerrar meses', reservada = true, solo_admin = true
  where clave = 'gastos.cerrar_mes';
insert into public.permisos_catalogo (clave, tipo, area, nombre, solo_admin, reservada)
values ('gastos.reabrir_mes', 'accion', 'administracion', 'Reabrir meses', false, true)
on conflict (clave) do update set nombre = excluded.nombre, reservada = true, solo_admin = false;

-- «Cerrar meses» viene con el rol Admin (Ceci y Marcos siguen pudiendo cerrar).
insert into public.rol_permisos (rol_key, permiso) values ('admin', 'gastos.cerrar_mes') on conflict do nothing;

-- Una reservada no va en un rol (salvo «Cerrar meses» en Admin).
create or replace function public._rol_permisos_reservadas()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from permisos_catalogo c where c.clave = new.permiso and c.reservada)
     and not (new.rol_key = 'admin' and new.permiso = 'gastos.cerrar_mes') then
    raise exception '"%" se da por persona, no por rol.', (select nombre from permisos_catalogo where clave = new.permiso);
  end if;
  return new;
end $$;
drop trigger if exists rol_permisos_reservadas on public.rol_permisos;
create trigger rol_permisos_reservadas before insert or update on public.rol_permisos
  for each row execute function public._rol_permisos_reservadas();

-- Admin tiene todo menos las reservadas, que van como en cualquier rol.
create or replace function public.persona_tiene_permiso(p_persona uuid, p_clave text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
    from profiles pr
    join permisos_catalogo c on c.clave = p_clave
    where pr.id = p_persona
      and pr.estado = 'activo'
      -- una pantalla o acción de un área que la persona no tiene no cuenta
      and (c.area is null or exists (select 1 from rol_areas ra where ra.rol_key = pr.rol and ra.area = c.area))
      and (
        (pr.rol = 'admin' and not c.reservada)
        or (
          (exists (select 1 from rol_permisos rp where rp.rol_key = pr.rol and rp.permiso = p_clave)
           or exists (select 1 from persona_permisos pp where pp.persona_id = pr.id and pp.permiso = p_clave and pp.efecto = 'agregar'))
          and not exists (select 1 from persona_permisos pp where pp.persona_id = pr.id and pp.permiso = p_clave and pp.efecto = 'quitar')
        )
      )
  );
$function$;

create or replace function public._permisos_resolver(p_es_admin boolean, p_areas text[], p_rol_permisos text[], p_agregar text[], p_quitar text[])
 RETURNS text[]
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(c.clave order by c.clave), '{}')
  from permisos_catalogo c
  where (c.area is null or c.area = any (coalesce(p_areas, '{}')))
    and (
      (p_es_admin and not c.reservada)
      or ((c.clave = any (coalesce(p_rol_permisos, '{}')) or c.clave = any (coalesce(p_agregar, '{}')))
          and not c.clave = any (coalesce(p_quitar, '{}')))
    );
$function$;

-- Dar o sacar una reservada: solo quien la tiene (Admin incluido).
create or replace function public._permisos_exigir_reservadas(p_claves text[])
returns void language plpgsql stable security definer set search_path = public as $$
declare
  v_falta text;
begin
  select c.nombre into v_falta
  from permisos_catalogo c
  where c.reservada and c.clave = any (coalesce(p_claves, '{}')) and not tiene_permiso(c.clave)
  order by c.nombre
  limit 1;
  if v_falta is not null then
    raise exception 'Solo quien tiene "%" la puede dar o sacar.', v_falta;
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Quién cierra y quién reabre
-- ---------------------------------------------------------------------------

create or replace function public._puede_cerrar_mes()
returns boolean language sql stable security definer set search_path = public as $$
  select es_admin() and tiene_permiso('gastos.cerrar_mes');
$$;

create or replace function public._puede_reabrir_mes()
returns boolean language sql stable security definer set search_path = public as $$
  select tiene_permiso('gastos.reabrir_mes');
$$;
revoke execute on function public._puede_reabrir_mes() from anon, public;
grant execute on function public._puede_reabrir_mes() to authenticated;

-- Quien reabre también ve el historial de los meses.
drop policy if exists "historial_cambios_lectura" on public.historial_cambios;
create policy "historial_cambios_lectura" on public.historial_cambios for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')) or (select _tesoreria_ver())
         or (tabla in ('periodos', 'periodos_pedidos') and (select _puede_reabrir_mes())));

-- ---------------------------------------------------------------------------
-- Pedidos de reapertura
-- ---------------------------------------------------------------------------

create table if not exists public.periodos_pedidos (
  id             uuid primary key default gen_random_uuid(),
  periodo        text not null references public.periodos(periodo) on delete cascade,
  motivo         text not null check (btrim(motivo) <> ''),
  estado         text not null default 'pendiente' check (estado in ('pendiente', 'aprobado', 'rechazado', 'cancelado')),
  pedido_por     uuid references public.profiles(id) on delete set null,
  pedido_en      timestamptz not null default now(),
  respondido_por uuid references public.profiles(id) on delete set null,
  respondido_en  timestamptz,
  respuesta      text
);
comment on table public.periodos_pedidos is 'G9: pedidos para reabrir un mes cerrado. Los hace quien cierra meses; los responde quien reabre.';
create unique index if not exists periodos_pedidos_un_pendiente on public.periodos_pedidos (periodo) where estado = 'pendiente';
create index if not exists periodos_pedidos_periodo on public.periodos_pedidos (periodo, pedido_en desc);

alter table public.periodos_pedidos enable row level security;
drop policy if exists "periodos_pedidos_lectura" on public.periodos_pedidos;
create policy "periodos_pedidos_lectura" on public.periodos_pedidos for select to authenticated
  using ((select _puede_cerrar_mes()) or (select _puede_reabrir_mes()));
revoke all on table public.periodos_pedidos from anon;
revoke insert, update, delete, truncate on table public.periodos_pedidos from authenticated;

drop trigger if exists periodos_pedidos_historial on public.periodos_pedidos;
create trigger periodos_pedidos_historial after insert or update or delete on public.periodos_pedidos
  for each row execute function public.historial_registrar();

-- A quiénes avisar de un pedido: las personas activas que pueden reabrir.
create or replace function public._quienes_reabren()
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(pr.id order by pr.id), '{}')
  from profiles pr
  where pr.estado = 'activo' and persona_tiene_permiso(pr.id, 'gastos.reabrir_mes');
$$;
revoke execute on function public._quienes_reabren() from anon, authenticated, public;

create or replace function public.periodos_pedir_reabrir(p_periodo text, p_motivo text)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_per    text := btrim(coalesce(p_periodo, ''));
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
  v_id     uuid;
begin
  if not _puede_cerrar_mes() then
    raise exception 'No tenés permiso para pedir que reabran un mes.';
  end if;
  if v_motivo is null then
    raise exception 'Contá por qué hay que reabrir el mes.';
  end if;
  perform pg_advisory_xact_lock(hashtext('periodos:' || v_per));
  if not _periodo_cerrado(v_per) then
    raise exception 'El mes % no está cerrado. Recargá la página.', v_per;
  end if;
  if exists (select 1 from periodos_pedidos where periodo = v_per and estado = 'pendiente') then
    raise exception 'Ya hay un pedido para reabrir %. Recargá la página.', v_per;
  end if;
  insert into periodos_pedidos (periodo, motivo, pedido_por) values (v_per, v_motivo, auth.uid())
  returning id into v_id;
  return jsonb_build_object('id', v_id, 'periodo', v_per, 'avisar', to_jsonb(_quienes_reabren()));
end $$;

create or replace function public.periodos_pedido_cancelar(p_id uuid)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  update periodos_pedidos
    set estado = 'cancelado', respondido_por = auth.uid(), respondido_en = now()
    where id = p_id and estado = 'pendiente' and pedido_por = auth.uid();
  if not found then
    raise exception 'El pedido ya no está pendiente o no es tuyo. Recargá la página.';
  end if;
end $$;

-- Reabre el mes (y da por aprobado su pedido pendiente). Devuelve a quién avisar.
create or replace function public._periodo_reabrir(p_periodo text, p_motivo text)
returns uuid language plpgsql volatile security definer set search_path = public as $$
declare
  v_pedido_por uuid;
begin
  perform pg_advisory_xact_lock(hashtext('periodos:' || p_periodo));
  if not _periodo_cerrado(p_periodo) then
    raise exception 'El mes % no está cerrado. Recargá la página.', p_periodo;
  end if;
  update periodos_pedidos
    set estado = 'aprobado', respondido_por = auth.uid(), respondido_en = now(), respuesta = p_motivo
    where periodo = p_periodo and estado = 'pendiente'
    returning pedido_por into v_pedido_por;
  perform _motivo(p_motivo);
  update periodos
    set estado = 'abierto', reabierto_por = auth.uid(), reabierto_en = now(), motivo = p_motivo, updated_at = now()
    where periodo = p_periodo;
  perform _motivo(null);
  return v_pedido_por;
end $$;
revoke execute on function public._periodo_reabrir(text, text) from anon, authenticated, public;

drop function if exists public.periodos_reabrir(text, text);
create function public.periodos_reabrir(p_periodo text, p_motivo text)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
  v_avisar uuid;
begin
  if not _puede_reabrir_mes() then
    raise exception 'Solo quien tiene «Reabrir meses» reabre un mes. Pedí que lo reabran.';
  end if;
  if v_motivo is null then
    raise exception 'Contá por qué se reabre el mes: queda en el historial.';
  end if;
  v_avisar := _periodo_reabrir(btrim(coalesce(p_periodo, '')), v_motivo);
  return jsonb_build_object('avisar', case when v_avisar is null then '[]'::jsonb else jsonb_build_array(v_avisar) end);
end $$;

create or replace function public.periodos_pedido_responder(p_id uuid, p_reabrir boolean, p_motivo text)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_p      periodos_pedidos%rowtype;
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
begin
  if not _puede_reabrir_mes() then
    raise exception 'Solo quien tiene «Reabrir meses» responde estos pedidos.';
  end if;
  select * into v_p from periodos_pedidos where id = p_id;
  if not found or v_p.estado <> 'pendiente' then
    raise exception 'El pedido ya no está pendiente. Recargá la página.';
  end if;
  if p_reabrir then
    perform _periodo_reabrir(v_p.periodo, coalesce(v_motivo, v_p.motivo));
  else
    if v_motivo is null then
      raise exception 'Contá por qué no se reabre: le llega a quien lo pidió.';
    end if;
    update periodos_pedidos
      set estado = 'rechazado', respondido_por = auth.uid(), respondido_en = now(), respuesta = v_motivo
      where id = p_id;
  end if;
  return jsonb_build_object('periodo', v_p.periodo, 'reabierto', p_reabrir,
                            'avisar', case when v_p.pedido_por is null then '[]'::jsonb else jsonb_build_array(v_p.pedido_por) end);
end $$;

revoke execute on function public.periodos_reabrir(text, text) from anon, public;
revoke execute on function public.periodos_pedir_reabrir(text, text) from anon, public;
revoke execute on function public.periodos_pedido_cancelar(uuid) from anon, public;
revoke execute on function public.periodos_pedido_responder(uuid, boolean, text) from anon, public;
grant execute on function public.periodos_reabrir(text, text) to authenticated;
grant execute on function public.periodos_pedir_reabrir(text, text) to authenticated;
grant execute on function public.periodos_pedido_cancelar(uuid) to authenticated;
grant execute on function public.periodos_pedido_responder(uuid, boolean, text) to authenticated;

-- La lista de meses, con el pedido pendiente (o el último no reabierto) de cada uno.
drop function if exists public.periodos_listar();
create function public.periodos_listar()
returns table (periodo text, estado text, cerrado_por_nombre text, cerrado_en timestamptz,
               reabierto_por_nombre text, reabierto_en timestamptz, motivo text,
               en_espera integer, cambios_fudo integer, sin_cuenta integer, gastos integer,
               pedido_id uuid, pedido_estado text, pedido_motivo text, pedido_por_nombre text, pedido_en timestamptz,
               pedido_mio boolean, pedido_respuesta text, pedido_respondido_por_nombre text, pedido_respondido_en timestamptz)
language plpgsql stable security definer set search_path = public as $$
declare
  v_hoy date := _hoy_ar();
begin
  if not (_puede_cerrar_mes() or _puede_reabrir_mes() or es_admin()) then
    raise exception 'No tenés permiso para ver los meses cerrados.';
  end if;
  return query
  with meses as (
    select to_char(m, 'YYYY-MM') as periodo
    from generate_series(date_trunc('month', v_hoy) - interval '11 months', date_trunc('month', v_hoy), interval '1 month') m
    union
    select p.periodo from periodos p
  )
  select m.periodo,
         coalesce(p.estado, 'abierto'),
         pc.nombre, p.cerrado_en, pr.nombre, p.reabierto_en, p.motivo,
         (select count(*)::int from gastos g
           where g.en_espera and g.estado <> 'Anulado' and to_char(g.fecha, 'YYYY-MM') = m.periodo),
         (select count(*)::int from gastos g
           where not g.en_espera and g.fudo_espera is not null
             and (_gasto_periodo(g.periodo, g.fecha) = m.periodo or left(g.fudo_espera->>'fecha', 7) = m.periodo)),
         (select count(*)::int from gastos g
           where not g.en_espera and g.estado <> 'Anulado' and g.cuenta is null and _gasto_periodo(g.periodo, g.fecha) = m.periodo),
         (select count(*)::int from gastos g
           where not g.en_espera and g.estado <> 'Anulado' and _gasto_periodo(g.periodo, g.fecha) = m.periodo),
         ped.id, ped.estado, ped.motivo, ppn.nombre, ped.pedido_en, ped.pedido_por = auth.uid(),
         ped.respuesta, prn.nombre, ped.respondido_en
  from meses m
  left join periodos p on p.periodo = m.periodo
  left join profiles pc on pc.id = p.cerrado_por
  left join profiles pr on pr.id = p.reabierto_por
  -- El pendiente; si no hay, el último no reabierto mientras el mes siga cerrado.
  left join lateral (
    select x.* from periodos_pedidos x
    where x.periodo = m.periodo
      and (x.estado = 'pendiente' or (x.estado = 'rechazado' and p.estado = 'cerrado' and x.respondido_en >= coalesce(p.cerrado_en, '-infinity')))
    order by (x.estado = 'pendiente') desc, x.pedido_en desc
    limit 1
  ) ped on true
  left join profiles ppn on ppn.id = ped.pedido_por
  left join profiles prn on prn.id = ped.respondido_por
  order by m.periodo desc;
end $$;
revoke execute on function public.periodos_listar() from anon, public;
grant execute on function public.periodos_listar() to authenticated;

-- El dueño: Ricardo Cabrera (Gerencia Directiva) reabre meses. Si no está, no hace nada.
insert into public.persona_permisos (persona_id, permiso, efecto)
select pr.id, 'gastos.reabrir_mes', 'agregar'
from public.profiles pr
where pr.nombre = 'Ricardo Cabrera' and pr.estado = 'activo'
  and not exists (select 1 from public.persona_permisos pp where pp.persona_id = pr.id and pp.permiso = 'gastos.reabrir_mes');

-- persona_guardar_acceso: Admin lleva ajustes de reservadas; dar o sacar una reservada exige tenerla.
CREATE OR REPLACE FUNCTION public.persona_guardar_acceso(p_persona uuid, p_rol text, p_ajustes jsonb, p_sucursales uuid[], p_pasar_a uuid[] DEFAULT NULL::uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_rol_antes text;
  v_areas text[];
  v_areas_antes text[];
  v_rol_permisos text[];
  v_agregar text[];
  v_quitar text[];
  v_antes text[];
  v_despues text[];
  v_cuenta uuid;
  v_vincular uuid;
  v_desvincular boolean := false;
  v_mover_de uuid;
  v_pasar uuid[] := array(select distinct x from unnest(coalesce(p_pasar_a, '{}')) x order by x);
  v_suc_antes uuid[];
  v_suc uuid[];
  v_pedidas uuid[] := array(select distinct s from unnest(coalesce(p_sucursales, '{}')) s order by s);
  v_falta text;
  v_ajustes_antes jsonb;
  v_ajustes jsonb;
  v_cambio jsonb := '{}'::jsonb;
begin
  perform _permisos_exigir_gestion();

  select rol into v_rol_antes from profiles where id = p_persona and estado = 'activo';
  if not found then
    raise exception 'La persona no existe o no está activa.';
  end if;
  if not exists (select 1 from roles where key = p_rol) then
    raise exception 'El rol no existe.';
  end if;
  if p_rol is distinct from v_rol_antes then
    if p_persona = auth.uid() then
      raise exception 'No podés cambiar tu propio rol.';
    end if;
    if (p_rol = 'admin' or v_rol_antes = 'admin') and not es_admin() then
      raise exception 'Solo Admin puede dar o sacar el rol Admin.';
    end if;
  end if;

  v_areas := array(select area from rol_areas where rol_key = p_rol order by area);
  v_areas_antes := array(select area from rol_areas where rol_key = v_rol_antes order by area);
  v_rol_permisos := array(select permiso from rol_permisos where rol_key = p_rol);

  -- Ajustes: solo los que difieren del rol y caen en sus áreas. Admin solo lleva
  -- los de las acciones reservadas (G9: Cerrar y Reabrir meses).
  if p_rol = 'admin' then
    v_agregar := array(select distinct a->>'permiso' from jsonb_array_elements(coalesce(p_ajustes, '[]')) a
                       join permisos_catalogo c on c.clave = a->>'permiso' and c.reservada
                       where a->>'efecto' = 'agregar');
    v_quitar := array(select distinct a->>'permiso' from jsonb_array_elements(coalesce(p_ajustes, '[]')) a
                      join permisos_catalogo c on c.clave = a->>'permiso' and c.reservada
                      where a->>'efecto' = 'quitar');
    v_agregar := _resta(_rol_normalizar(v_areas, v_agregar), v_rol_permisos);
    v_quitar := array(select x from unnest(v_quitar) x where x = any (v_rol_permisos) order by x);
  else
    v_agregar := array(select distinct a->>'permiso' from jsonb_array_elements(coalesce(p_ajustes, '[]')) a
                       where a->>'efecto' = 'agregar');
    v_quitar := array(select distinct a->>'permiso' from jsonb_array_elements(coalesce(p_ajustes, '[]')) a
                      where a->>'efecto' = 'quitar');
    if exists (select 1 from jsonb_array_elements(coalesce(p_ajustes, '[]')) a
               where coalesce(a->>'efecto', '') not in ('agregar', 'quitar')) then
      raise exception 'Ajuste inválido: el efecto es "agregar" o "quitar".';
    end if;
    if exists (select 1 from unnest(v_quitar) x where not exists (select 1 from permisos_catalogo c where c.clave = x)) then
      raise exception 'Permiso desconocido.';
    end if;
    perform _permisos_validar(v_agregar);
    v_agregar := _resta(_rol_normalizar(v_areas, v_agregar), v_rol_permisos);
    v_quitar := array(select x from unnest(v_quitar) x where x = any (v_rol_permisos) order by x);
  end if;

  v_antes := _permisos_actuales(p_persona);
  v_despues := _permisos_resolver(p_rol = 'admin', v_areas, v_rol_permisos, v_agregar, v_quitar);
  perform _permisos_exigir_facturas_con_plata(v_despues);
  perform _permisos_exigir_areas(_resta(v_areas, v_areas_antes));
  perform _permisos_exigir_que_tenga(_resta(v_despues, v_antes));
  -- G9: una reservada solo la da o la saca quien la tiene (aunque sea Admin).
  perform _permisos_exigir_reservadas(_resta(v_despues, v_antes) || _resta(v_antes, v_despues));

  -- Sucursales
  v_suc_antes := array(select local_config_id from persona_sucursales where persona_id = p_persona order by local_config_id);
  select id into v_cuenta from locales_config where cuenta_local_id = p_persona;
  if exists (select 1 from unnest(v_pedidas) s where not exists (select 1 from locales_config lc where lc.id = s)) then
    raise exception 'Sucursal desconocida.';
  end if;

  if p_rol = 'admin' then
    -- Admin entra a todas: no se le piden ni se le cambian.
    v_suc := v_suc_antes;
  elsif p_rol = 'local' then
    -- Una cuenta de local va con una sola sucursal, la suya.
    if cardinality(v_pedidas) > 1 then
      raise exception 'Una cuenta de local va con una sola sucursal: elegí cuál.';
    end if;
    if v_cuenta is null then
      if cardinality(v_pedidas) <> 1 then
        raise exception 'Una cuenta de local va con una sola sucursal: elegí cuál.';
      end if;
      select lc.sucursal into v_falta from locales_config lc
      where lc.id = v_pedidas[1] and lc.cuenta_local_id is not null and lc.cuenta_local_id <> p_persona;
      if v_falta is not null then
        raise exception '"%" ya tiene su cuenta de local.', v_falta;
      end if;
      v_vincular := v_pedidas[1];
      v_suc := v_pedidas;
    elsif cardinality(v_pedidas) = 1 and v_pedidas[1] <> v_cuenta then
      -- T9: la cuenta pasa a otra sucursal, que no tenga cuenta. Los pedidos que
      -- ya hizo siguen siendo de la cuenta (pedidos.local_id).
      select lc.sucursal into v_falta from locales_config lc
      where lc.id = v_pedidas[1] and lc.cuenta_local_id is not null;
      if v_falta is not null then
        raise exception '"%" ya tiene su cuenta de local.', v_falta;
      end if;
      if not exists (select 1 from locales_config lc where lc.id = v_pedidas[1] and lc.activo) then
        raise exception 'La sucursal no está activa.';
      end if;
      v_mover_de := v_cuenta;
      v_desvincular := true;
      v_vincular := v_pedidas[1];
      v_suc := v_pedidas;
    else
      v_suc := array[v_cuenta];
    end if;
  else
    v_desvincular := v_cuenta is not null;
    if 'locales' = any (v_areas) then
      v_suc := v_pedidas;
      if cardinality(v_suc) = 0 then
        raise exception 'Elegí al menos una sucursal: su rol entra a Locales.';
      end if;
    else
      v_suc := '{}';
    end if;
  end if;

  -- Nadie da una sucursal que no tiene.
  if not es_admin() then
    select lc.sucursal into v_falta
    from locales_config lc
    where lc.id = any (v_suc) and not lc.id = any (v_suc_antes)
      and not exists (select 1 from mis_sucursales() m where m = lc.id)
    order by lc.orden
    limit 1;
    if v_falta is not null then
      raise exception 'No podés dar la sucursal "%": no la tenés.', v_falta;
    end if;
  end if;

  -- T9: al mover la cuenta, a quienes tenían la sucursal vieja también la nueva.
  -- Solo personas activas que no son Admin ni Local, con un rol que entra a
  -- Locales y que tenían la vieja. La vieja no se les saca.
  if cardinality(v_pasar) > 0 then
    if v_mover_de is null then
      raise exception 'La sucursal nueva solo se pasa a otros al mover una cuenta de local de sucursal.';
    end if;
    v_falta := null;
    select coalesce(pr.nombre, 'Una de las personas') into v_falta
    from unnest(v_pasar) x
    left join profiles pr on pr.id = x and pr.estado = 'activo'
    where pr.id is null or x = p_persona or pr.rol in ('admin', 'local')
       or not exists (select 1 from rol_areas ra where ra.rol_key = pr.rol and ra.area = 'locales')
       or not exists (select 1 from persona_sucursales ps where ps.persona_id = x and ps.local_config_id = v_mover_de)
    limit 1;
    if v_falta is not null then
      raise exception '% no puede recibir la sucursal nueva: no tenía la anterior o su rol no entra a Locales.', v_falta;
    end if;
  end if;

  v_ajustes_antes := coalesce((select jsonb_agg(jsonb_build_object('permiso', permiso, 'efecto', efecto) order by permiso)
                               from persona_permisos where persona_id = p_persona), '[]');

  -- Escribir
  if p_rol is distinct from v_rol_antes then
    update profiles set rol = p_rol where id = p_persona;
    v_cambio := v_cambio || jsonb_build_object('rol', jsonb_build_array(v_rol_antes, p_rol));
  end if;

  -- Los ajustes de áreas que el rol no tiene hoy no se tocan (salvo Admin, que no lleva).
  delete from persona_permisos pp
  using permisos_catalogo c
  where pp.persona_id = p_persona and c.clave = pp.permiso
    and (p_rol = 'admin' or c.area is null or c.area = any (v_areas));
  insert into persona_permisos (persona_id, permiso, efecto)
  select p_persona, a, 'agregar' from unnest(v_agregar) a
  union all
  select p_persona, q, 'quitar' from unnest(v_quitar) q;

  if v_desvincular then
    update locales_config set cuenta_local_id = null where cuenta_local_id = p_persona;
  end if;
  if v_vincular is not null then
    update locales_config set cuenta_local_id = p_persona where id = v_vincular;
  end if;
  delete from persona_sucursales where persona_id = p_persona and not local_config_id = any (v_suc);
  insert into persona_sucursales (persona_id, local_config_id)
  select p_persona, s from unnest(v_suc) s on conflict do nothing;

  if cardinality(v_pasar) > 0 then
    insert into permisos_historial (persona_id, rol_key, cambio, hecho_por)
    select pr.id, pr.rol, jsonb_build_object(
      'tipo', 'persona',
      'sucursales_agrega', jsonb_build_array((select sucursal from locales_config where id = v_vincular)),
      'por_cuenta_local', jsonb_build_array(
        (select sucursal from locales_config where id = v_mover_de),
        (select sucursal from locales_config where id = v_vincular))), auth.uid()
    from profiles pr
    where pr.id = any (v_pasar)
      and not exists (select 1 from persona_sucursales ps where ps.persona_id = pr.id and ps.local_config_id = v_vincular);
    insert into persona_sucursales (persona_id, local_config_id)
    select x, v_vincular from unnest(v_pasar) x on conflict do nothing;
  end if;

  v_ajustes := coalesce((select jsonb_agg(jsonb_build_object('permiso', permiso, 'efecto', efecto) order by permiso)
                         from persona_permisos where persona_id = p_persona), '[]');

  -- Historial: rol, lo que gana o pierde, y las sucursales (por nombre, para leerlo después).
  if cardinality(_resta(v_despues, v_antes)) > 0 then
    v_cambio := v_cambio || jsonb_build_object('gana', _resta(v_despues, v_antes));
  end if;
  if cardinality(_resta(v_antes, v_despues)) > 0 then
    v_cambio := v_cambio || jsonb_build_object('pierde', _resta(v_antes, v_despues));
  end if;
  if v_suc is distinct from v_suc_antes then
    v_cambio := v_cambio || jsonb_build_object(
      'sucursales_agrega', to_jsonb(array(select lc.sucursal from locales_config lc
                                          where lc.id = any (v_suc) and not lc.id = any (v_suc_antes) order by lc.orden)),
      'sucursales_quita', to_jsonb(array(select lc.sucursal from locales_config lc
                                         where lc.id = any (v_suc_antes) and not lc.id = any (v_suc) order by lc.orden)));
  end if;
  if v_mover_de is not null then
    v_cambio := v_cambio || jsonb_build_object('cuenta_local', jsonb_build_array(
      (select sucursal from locales_config where id = v_mover_de),
      (select sucursal from locales_config where id = v_vincular)));
  end if;
  if v_cambio = '{}'::jsonb and v_ajustes is distinct from v_ajustes_antes then
    v_cambio := jsonb_build_object('ajustes', true);
  end if;

  if v_cambio <> '{}'::jsonb then
    insert into permisos_historial (persona_id, rol_key, cambio, hecho_por)
    values (p_persona, p_rol, v_cambio || jsonb_build_object('tipo', 'persona'), auth.uid());
  end if;
end;
$function$;

-- El aviso de mes cerrado: reabrir ahora se pide.
create or replace function public._periodo_abierto(p_periodo text)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if p_periodo is null then
    return;
  end if;
  -- El mismo lock que periodos_cerrar/reabrir, compartido: un cierre espera a lo que está en curso.
  perform pg_advisory_xact_lock_shared(hashtext('periodos:' || p_periodo));
  if _periodo_cerrado(p_periodo) then
    raise exception 'El mes % está cerrado: para cambiar algo de ese mes, pedí que lo reabran en Gastos › Cerrar mes.', p_periodo
      using errcode = 'P0001', hint = 'mes_cerrado';
  end if;
end $$;
