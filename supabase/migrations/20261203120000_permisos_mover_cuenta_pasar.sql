-- Épica roles y permisos, T9 (QA del 03-12): al mover una cuenta de local,
-- pasarles también la sucursal nueva a quienes tenían la vieja.
--
-- El selector de Locales lista las sucursales con cuenta dentro de las que cada
-- persona tiene. Al mover la cuenta de A a B, quien tenía A la dejaba de ver y no
-- recibía B. persona_guardar_acceso suma p_pasar_a (opcional): personas que
-- tenían A y reciben también B, en la misma transacción y con historial
-- ('por_cuenta_local': [A, B]). A no se les saca.
--
-- Cambia la firma (5 parámetros, el último con default): se borra la de 4 para
-- que no haya dos versiones. El código anterior la llama con 4 argumentos por
-- nombre y sigue andando.

drop function if exists public.persona_guardar_acceso(uuid, text, jsonb, uuid[]);

create or replace function public.persona_guardar_acceso(p_persona uuid, p_rol text, p_ajustes jsonb, p_sucursales uuid[], p_pasar_a uuid[] default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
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

  -- Ajustes: solo los que difieren del rol y caen en sus áreas. Admin no lleva.
  if p_rol = 'admin' then
    v_agregar := '{}';
    v_quitar := '{}';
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
$$;
revoke all on function public.persona_guardar_acceso(uuid, text, jsonb, uuid[], uuid[]) from public, anon;
grant execute on function public.persona_guardar_acceso(uuid, text, jsonb, uuid[], uuid[]) to authenticated;
