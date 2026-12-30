-- ============================================================================
-- Plan de cuentas editable (30-12): Ricardo lo cambia desde Gastos › Plan de cuentas.
--
-- - plan_cuentas.activa: una cuenta apagada no se ofrece más; lo cargado queda igual y sigue sumando.
-- - plan_cuentas.del_sistema: las que el código usa por su cuenta. Solo se les cambia el nombre y la descripción.
-- - «Editar el plan de cuentas» es una acción reservada (G9): Admin no la tiene por ser Admin, se da por persona.
-- - Todo pasa por funciones: la tabla sigue sin permiso de escritura. Cada cambio queda en historial_cambios y se deshace.
-- - El rubro y la categoría de un gasto se leen del plan: al renombrar no hay que tocar los gastos (ni los de meses cerrados).
-- - tablero_comportamiento (variable, fijo o fuera) deja de poder escribirse con «tesoreria.gestionar».
--
-- Escenarios: docs/gastos/escenarios-plan-cuentas.sql. Reversión: docs/gastos/down/20261231150000_plan_cuentas_editar.sql
-- ============================================================================

-- ---------------------------------------------------------------------------- 1. columnas

alter table public.plan_cuentas
  add column if not exists activa boolean not null default true,
  add column if not exists del_sistema boolean not null default false;
comment on column public.plan_cuentas.activa is 'false = apagada: no se elige más. Lo que ya la usa queda igual.';
comment on column public.plan_cuentas.del_sistema is 'La usa el código (compras internas, facturas de compras, aportes, solo crédito fiscal): no se apaga, mueve ni borra.';

update public.plan_cuentas set del_sistema = true
  where codigo in ('5.1.01.01', '5.1.04.01', '5.1.04.02', '1.4.01.03', '3.2.01.01') and not del_sistema;

-- ---------------------------------------------------------------------------- 2. permiso

insert into public.permisos_catalogo (clave, tipo, area, nombre, solo_admin, reservada)
values ('plan_cuentas.editar', 'accion', 'administracion', 'Editar el plan de cuentas', false, true)
on conflict (clave) do update set nombre = excluded.nombre, reservada = true, solo_admin = false;

-- El dueño (Gerencia Directiva) lo edita, y para eso ve la pantalla. Si no está, no hace nada.
insert into public.persona_permisos (persona_id, permiso, efecto)
select pr.id, x.permiso, 'agregar'
from public.profiles pr
cross join (values ('plan_cuentas.editar'), ('pantalla:plan_cuentas')) x(permiso)
where pr.nombre = 'Ricardo Cabrera' and pr.estado = 'activo'
  and not exists (select 1 from public.rol_permisos rp where rp.rol_key = pr.rol and rp.permiso = x.permiso)
  and not exists (select 1 from public.persona_permisos pp where pp.persona_id = pr.id and pp.permiso = x.permiso);

create or replace function public._plan_cuentas_editar()
returns boolean language sql stable security definer set search_path = public as $$
  select tiene_permiso('plan_cuentas.editar');
$$;
revoke execute on function public._plan_cuentas_editar() from anon, public;
grant execute on function public._plan_cuentas_editar() to authenticated;

-- ---------------------------------------------------------------------------- 3. historial

-- Como historial_registrar(), para tablas sin columna «id». Deja afuera lo que se calcula solo (orden y nombres heredados).
create or replace function public._plan_cuentas_historial()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  c_solas   text[] := array['orden', 'rubro_gasto', 'categoria_gasto'];
  v_viejo   jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  v_nuevo   jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  v_fila    jsonb := coalesce(v_nuevo, v_viejo);
  v_id      text := coalesce(v_fila->>'codigo', (v_fila->>'tablero') || '|' || (v_fila->>'agrupacion'));
  v_detalle jsonb := nullif(current_setting('app.plan_detalle', true), '')::jsonb;
  v_antes   jsonb;
  v_despues jsonb;
begin
  if tg_op = 'UPDATE' then
    select jsonb_object_agg(k, v_viejo->k), jsonb_object_agg(k, v_nuevo->k) into v_antes, v_despues
    from jsonb_object_keys(v_nuevo) k
    where v_viejo->k is distinct from v_nuevo->k and not k = any (c_solas);
    if v_despues is null then return null; end if;
    v_despues := v_despues || coalesce(v_detalle, '{}');
  else
    v_antes := v_viejo;
    v_despues := v_nuevo;
  end if;
  insert into historial_cambios (tabla, registro_id, accion, antes, despues)
  values (tg_table_name, v_id, case tg_op when 'INSERT' then 'alta' when 'DELETE' then 'baja' else 'edicion' end, v_antes, v_despues);
  return null;
end $$;

drop trigger if exists plan_cuentas_historial on public.plan_cuentas;
create trigger plan_cuentas_historial after insert or update or delete on public.plan_cuentas
  for each row execute function public._plan_cuentas_historial();
drop trigger if exists tablero_comportamiento_historial on public.tablero_comportamiento;
create trigger tablero_comportamiento_historial after insert or update or delete on public.tablero_comportamiento
  for each row execute function public._plan_cuentas_historial();

-- El tablero se cambia solo con tablero_comportamiento_guardar().
drop policy if exists tablero_comportamiento_cambia on public.tablero_comportamiento;
revoke insert, update, delete, truncate on public.tablero_comportamiento from anon, authenticated;

-- ---------------------------------------------------------------------------- 4. ayudas

-- El orden sale del número, y cada renglón lleva el nombre de su rubro y su categoría.
create or replace function public._plan_cuentas_acomodar()
returns void language sql security definer set search_path = public as $$
  update plan_cuentas p
  set orden = x.orden, rubro_gasto = x.rubro, categoria_gasto = x.categoria
  from (
    select c.codigo, row_number() over (order by string_to_array(c.codigo, '.')::int[])::int as orden,
           case c.nivel when 1 then null when 2 then c.nombre when 3 then p1.nombre else p2.nombre end as rubro,
           case c.nivel when 3 then c.nombre when 4 then p1.nombre end as categoria
    from plan_cuentas c
    left join plan_cuentas p1 on p1.codigo = c.padre
    left join plan_cuentas p2 on p2.codigo = p1.padre
  ) x
  where x.codigo = p.codigo
    and (p.orden, p.rubro_gasto, p.categoria_gasto) is distinct from (x.orden, x.rubro, x.categoria);
$$;

-- 1.4.01.03 compartía el orden con 1.4.01.02: se numeran de nuevo. Los nombres heredados no cambian.
select public._plan_cuentas_acomodar();

-- El número siguiente dentro de un grupo. No repite el de una que se borró o se movió: su historial es de otra cuenta.
create or replace function public._plan_cuentas_codigo_nuevo(p_padre text)
returns text language plpgsql stable security definer set search_path = public as $$
declare v_n int;
begin
  select coalesce(max(substring(c from length(p_padre) + 2)::int), 0) + 1 into v_n
  from (select codigo from plan_cuentas
        union all select registro_id from historial_cambios where tabla = 'plan_cuentas'
        union all select antes->>'codigo' from historial_cambios where tabla = 'plan_cuentas') x(c)
  where c ~ ('^' || replace(p_padre, '.', '\.') || '\.[0-9]+$');
  if v_n > 99 then raise exception 'Ese grupo ya tiene 99 números usados.'; end if;
  return p_padre || '.' || lpad(v_n::text, 2, '0');
end $$;

-- Qué usa una cuenta: lo cargado (gastos y movimientos) y lo que la va a seguir usando (reglas, plantillas y proveedores).
create or replace function public._plan_cuenta_uso(p_codigo text)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'gastos', (select count(*) from gastos where cuenta = p_codigo),
    'movimientos', (select count(*) from movimientos_cuentas where cuenta = p_codigo),
    'reglas', (select count(*) from gastos_fudo_equivalencias where cuenta = p_codigo),
    'repite', (select count(*) from gastos_recurrentes where cuenta = p_codigo),
    'proveedores', (select count(*) from proveedores where cuenta = p_codigo),
    -- La de las facturas de compras se elige en la configuración: también es del sistema.
    'fija', (select del_sistema from plan_cuentas where codigo = p_codigo)
      or exists (select 1 from compras_config where clave = 'gasto.cuenta' and valor #>> '{}' = p_codigo));
$$;

create or replace function public.plan_cuenta_uso(p_codigo text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not _plan_cuentas_editar() then raise exception 'No tenés permiso para editar el plan de cuentas.'; end if;
  return _plan_cuenta_uso(p_codigo);
end $$;

-- La cuenta lista para cambiarla: con el permiso comprobado y sin que otro la cambie a la vez.
create or replace function public._plan_cuenta_tomar(p_codigo text)
returns plan_cuentas language plpgsql security definer set search_path = public as $$
declare v plan_cuentas;
begin
  if not _plan_cuentas_editar() then raise exception 'No tenés permiso para editar el plan de cuentas.'; end if;
  perform pg_advisory_xact_lock(hashtext('plan_cuentas'));
  perform set_config('app.plan_detalle', '', true);
  if p_codigo is not null then
    select * into v from plan_cuentas where codigo = p_codigo;
    if not found then raise exception 'Esa cuenta ya no existe. Recargá la página.'; end if;
  end if;
  return v;
end $$;

-- Nunca se usó: se puede mover o borrar.
create or replace function public._plan_cuenta_exigir_sin_uso(p_cuenta plan_cuentas, p_accion text)
returns void language plpgsql stable security definer set search_path = public as $$
declare u jsonb := _plan_cuenta_uso(p_cuenta.codigo);
begin
  if (u->>'fija')::boolean then
    raise exception '«%» la usa el sistema: solo se le puede cambiar el nombre y la descripción.', p_cuenta.nombre;
  end if;
  if (u->>'gastos')::int + (u->>'movimientos')::int + (u->>'reglas')::int + (u->>'repite')::int + (u->>'proveedores')::int > 0 then
    raise exception '«%» ya se usó y no se puede %. Apagala: lo cargado queda igual y no se ofrece más.', p_cuenta.nombre, p_accion;
  end if;
end $$;

-- Un nombre válido y que no se repita dentro del mismo grupo.
create or replace function public._plan_cuenta_nombre(p_nombre text, p_padre text, p_codigo text)
returns text language plpgsql stable security definer set search_path = public as $$
declare v text := btrim(regexp_replace(coalesce(p_nombre, ''), '\s+', ' ', 'g'));
begin
  if v = '' then raise exception 'Escribí el nombre.'; end if;
  if length(v) > 80 then raise exception 'El nombre puede tener hasta 80 letras.'; end if;
  if exists (select 1 from plan_cuentas where padre = p_padre and codigo is distinct from p_codigo and _gastos_norm(nombre) = _gastos_norm(v)) then
    raise exception 'Ya hay una con el nombre «%» en ese grupo.', v;
  end if;
  return v;
end $$;

-- La línea del Resumen por local en la que cae una cuenta: tiene que existir, o el gasto quedaría sin clasificar.
create or replace function public._plan_cuenta_linea(p_tablero text, p_linea text)
returns text language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from tablero_comportamiento where tablero = p_tablero and agrupacion = p_linea) then
    raise exception 'Elegí en qué línea del Resumen por local cae la cuenta, para los locales y para la fábrica.';
  end if;
  return p_linea;
end $$;

-- Si se elige en Gastos, según dónde está. En los costos y gastos, siempre; en ingresos y Ganancias, nunca.
create or replace function public._plan_cuenta_uso_gastos(p_tipo text, p_se_elige boolean)
returns text language sql immutable as $$
  select case when p_tipo = 'Resultado · Costo y gasto' then 'gasto'
              when p_tipo like 'Resultado%' then null
              when p_se_elige then 'otro_pago' end;
$$;

-- El grupo donde va una cuenta (una categoría) o una categoría (un rubro).
create or replace function public._plan_cuenta_grupo(p_padre text, p_nivel int)
returns plan_cuentas language plpgsql stable security definer set search_path = public as $$
declare v plan_cuentas;
begin
  select * into v from plan_cuentas where codigo = p_padre and nivel = p_nivel - 1;
  if not found then raise exception 'Elegí dónde va: una cuenta va en una categoría y una categoría, en un rubro.'; end if;
  if exists (select 1 from plan_cuentas where padre = p_padre and uso_gastos = 'compra_interna') then
    raise exception 'Las compras a la fábrica las maneja el sistema: ahí no se agregan cuentas.';
  end if;
  return v;
end $$;

-- ---------------------------------------------------------------------------- 5. agregar y cambiar

-- p_codigo null = agregar: p_datos lleva padre, nombre, incluye y, si es una cuenta, tablero_locales, tablero_fabrica y
-- se_elige. Al cambiar, solo se toca lo que viene en p_datos. Devuelve el código.
create or replace function public.plan_cuenta_guardar(p_codigo text, p_datos jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare
  v       plan_cuentas := _plan_cuenta_tomar(p_codigo);
  g       plan_cuentas;
  v_texto text := nullif(btrim(p_datos->>'incluye'), '');
  v_cod   text := p_codigo;
  v_loc   text;
  v_fab   text;
begin
  if length(v_texto) > 500 then raise exception 'La descripción puede tener hasta 500 letras.'; end if;

  if p_codigo is null then
    if exists (select 1 from plan_cuentas where codigo = p_datos->>'padre' and nivel = 1) then
      raise exception 'Los grupos grandes y los rubros no se agregan desde acá.';
    end if;
    g := _plan_cuenta_grupo(p_datos->>'padre', case when exists (select 1 from plan_cuentas where codigo = p_datos->>'padre' and nivel = 2) then 3 else 4 end);
    v.nombre := _plan_cuenta_nombre(p_datos->>'nombre', g.codigo, null);
    v_cod := _plan_cuentas_codigo_nuevo(g.codigo);
    if g.nivel = 3 then
      v_loc := _plan_cuenta_linea('locales', p_datos->>'tablero_locales');
      v_fab := _plan_cuenta_linea('fabrica', p_datos->>'tablero_fabrica');
    end if;
    insert into plan_cuentas (codigo, nombre, nivel, padre, imputable, tipo, incluye, tablero_locales, tablero_fabrica, uso_gastos, orden, incluye_propuesto)
    values (v_cod, v.nombre, g.nivel + 1, g.codigo, g.nivel = 3, g.tipo, v_texto, v_loc, v_fab,
            case when g.nivel = 3 then _plan_cuenta_uso_gastos(g.tipo, coalesce((p_datos->>'se_elige')::boolean, false)) end, 0, false);
  else
    if v.nivel = 1 then raise exception 'Los grupos grandes del plan no se cambian.'; end if;
    v_loc := case when v.imputable and p_datos ? 'tablero_locales' then p_datos->>'tablero_locales' else v.tablero_locales end;
    v_fab := case when v.imputable and p_datos ? 'tablero_fabrica' then p_datos->>'tablero_fabrica' else v.tablero_fabrica end;
    if (v_loc, v_fab) is distinct from (v.tablero_locales, v.tablero_fabrica) then
      if (_plan_cuenta_uso(p_codigo)->>'fija')::boolean then
        raise exception '«%» la usa el sistema: solo se le puede cambiar el nombre y la descripción.', v.nombre;
      end if;
      v_loc := _plan_cuenta_linea('locales', v_loc);
      v_fab := _plan_cuenta_linea('fabrica', v_fab);
    end if;
    update plan_cuentas set
      nombre = case when p_datos ? 'nombre' then _plan_cuenta_nombre(p_datos->>'nombre', v.padre, v.codigo) else v.nombre end,
      incluye = case when p_datos ? 'incluye' then v_texto else v.incluye end,
      -- Al escribir el texto deja de ser una propuesta.
      incluye_propuesto = v.incluye_propuesto and not (p_datos ? 'incluye' and v_texto is distinct from v.incluye),
      tablero_locales = v_loc, tablero_fabrica = v_fab
    where codigo = p_codigo;
  end if;
  perform _plan_cuentas_acomodar();
  return v_cod;
end $$;

-- ---------------------------------------------------------------------------- 6. apagar, encender, mover y borrar

-- Si hay reglas de Fudo, gastos que se repiten (también pausados: se pueden reactivar) o proveedores que la usan, pasan a
-- p_pasa_a. Lo cargado no se toca. Una plantilla con una cuenta apagada cortaría la generación de todas.
create or replace function public.plan_cuenta_apagar(p_codigo text, p_pasa_a text default null)
returns void language plpgsql security definer set search_path = public as $$
declare
  v     plan_cuentas := _plan_cuenta_tomar(p_codigo);
  u     jsonb := _plan_cuenta_uso(p_codigo);
  v_a   text := nullif(btrim(p_pasa_a), '');
  v_reg jsonb; v_rep jsonb; v_pro jsonb;
begin
  if not v.imputable then raise exception 'Se apagan las cuentas, no los rubros ni las categorías.'; end if;
  if (u->>'fija')::boolean then
    raise exception '«%» la usa el sistema: solo se le puede cambiar el nombre y la descripción.', v.nombre;
  end if;
  if not v.activa then return; end if;

  if (u->>'reglas')::int + (u->>'repite')::int + (u->>'proveedores')::int > 0 then
    if v_a is null then
      raise exception 'Elegí a qué cuenta pasan las reglas de Fudo, los gastos que se repiten y los proveedores que usan «%».', v.nombre;
    end if;
    if v_a = p_codigo or not exists (select 1 from plan_cuentas where codigo = v_a and activa and imputable and uso_gastos in ('gasto', 'otro_pago')) then
      raise exception 'Elegí otra cuenta: tiene que estar encendida y usarse en Gastos.';
    end if;
    with x as (update gastos_fudo_equivalencias set cuenta = v_a, actualizado_por = auth.uid(), updated_at = now() where cuenta = p_codigo returning etiqueta)
      select coalesce(jsonb_agg(etiqueta), '[]') into v_reg from x;
    with x as (update gastos_recurrentes set cuenta = v_a where cuenta = p_codigo returning id) select coalesce(jsonb_agg(id), '[]') into v_rep from x;
    with x as (update proveedores set cuenta = v_a where cuenta = p_codigo returning id) select coalesce(jsonb_agg(id), '[]') into v_pro from x;
    perform set_config('app.plan_detalle', jsonb_build_object('pasa_a',
      jsonb_build_object('cuenta', v_a, 'reglas', v_reg, 'repite', v_rep, 'proveedores', v_pro))::text, true);
  end if;
  update plan_cuentas set activa = false where codigo = p_codigo;
  perform set_config('app.plan_detalle', '', true);
end $$;

create or replace function public.plan_cuenta_encender(p_codigo text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform _plan_cuenta_tomar(p_codigo);
  update plan_cuentas set activa = true where codigo = p_codigo and not activa;
end $$;

-- Mover cambia el número: solo si nunca se usó. Devuelve el código nuevo.
create or replace function public.plan_cuenta_mover(p_codigo text, p_padre text)
returns text language plpgsql security definer set search_path = public as $$
declare
  v     plan_cuentas := _plan_cuenta_tomar(p_codigo);
  g     plan_cuentas;
  v_cod text;
begin
  if not v.imputable then raise exception 'Se mueven las cuentas, no los rubros ni las categorías.'; end if;
  if v.padre = p_padre then return p_codigo; end if;
  perform _plan_cuenta_exigir_sin_uso(v, 'mover');
  g := _plan_cuenta_grupo(p_padre, 4);
  perform _plan_cuenta_nombre(v.nombre, p_padre, p_codigo);
  v_cod := _plan_cuentas_codigo_nuevo(p_padre);
  update plan_cuentas set codigo = v_cod, padre = p_padre, tipo = g.tipo, uso_gastos = _plan_cuenta_uso_gastos(g.tipo, v.uso_gastos is not null)
    where codigo = p_codigo;
  perform _plan_cuentas_acomodar();
  return v_cod;
end $$;

create or replace function public.plan_cuenta_borrar(p_codigo text)
returns void language plpgsql security definer set search_path = public as $$
declare v plan_cuentas := _plan_cuenta_tomar(p_codigo);
begin
  if v.nivel < 3 then raise exception 'Los grupos grandes y los rubros no se borran.'; end if;
  if exists (select 1 from plan_cuentas where padre = p_codigo) then
    raise exception '«%» tiene cuentas adentro: borralas o movelas primero.', v.nombre;
  end if;
  perform _plan_cuenta_exigir_sin_uso(v, 'borrar');
  delete from plan_cuentas where codigo = p_codigo;
  perform _plan_cuentas_acomodar();
end $$;

-- ---------------------------------------------------------------------------- 7. variable, fijo o fuera

create or replace function public.tablero_comportamiento_guardar(p_tablero text, p_agrupacion text, p_comportamiento text)
returns void language plpgsql security definer set search_path = public as $$
begin
  perform _plan_cuenta_tomar(null);
  if p_comportamiento is null or p_comportamiento not in ('variable', 'fijo', 'fuera') then
    raise exception 'Elegí si es variable, fijo o queda afuera.';
  end if;
  if p_agrupacion = '—' or p_agrupacion like 'Ventas%' or p_agrupacion like 'No va %' then
    raise exception 'Esa línea siempre queda afuera del resultado.';
  end if;
  update tablero_comportamiento set comportamiento = p_comportamiento where tablero = p_tablero and agrupacion = p_agrupacion;
  if not found then raise exception 'Esa línea ya no existe. Recargá la página.'; end if;
end $$;

-- ---------------------------------------------------------------------------- 8. deshacer

-- Solo se deshace el último cambio de cada cuenta o línea. Si se movió, sigue siendo la misma cuenta con otro número.
create or replace function public._plan_cambio_es_ultimo(p_id bigint, p_tabla text, p_registro text)
returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from historial_cambios x where x.tabla = p_tabla and x.id > p_id
                     and (x.registro_id = p_registro or x.antes->>'codigo' = p_registro));
$$;

-- Cómo se llama hoy la cuenta de un cambio (o cómo se llamaba al borrarla), aunque después haya cambiado de número.
create or replace function public._plan_cambio_nombre(p_id bigint, p_registro text)
returns text language plpgsql stable security definer set search_path = public as $$
declare
  v_id  bigint := p_id;
  v_cod text := p_registro;
  h     historial_cambios;
begin
  loop
    select * into h from historial_cambios x
      where x.tabla = 'plan_cuentas' and x.id > v_id
        and ((x.accion = 'edicion' and x.antes->>'codigo' = v_cod) or (x.accion = 'baja' and x.registro_id = v_cod))
      order by x.id limit 1;
    exit when not found;
    if h.accion = 'baja' then return h.antes->>'nombre'; end if;
    v_id := h.id;
    v_cod := h.registro_id;
  end loop;
  return (select nombre from plan_cuentas where codigo = v_cod);
end $$;

-- El historial, de todo el plan o de una cuenta (también con los números que tuvo antes), con el nombre de quien hizo cada
-- cambio: quien edita sin ser Admin no puede leer los perfiles de los demás.
create or replace function public.plan_cuentas_cambios(p_codigo text default null, p_limite int default 100)
returns table (id bigint, tabla text, registro text, accion text, antes jsonb, despues jsonb, en timestamptz, persona text, nombre text, se_deshace boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not _plan_cuentas_editar() then raise exception 'No tenés permiso para editar el plan de cuentas.'; end if;
  return query
  with recursive codigos(c) as (
    select p_codigo where p_codigo is not null
    union select h.antes->>'codigo' from historial_cambios h join codigos on h.registro_id = c
      where h.tabla = 'plan_cuentas' and h.accion = 'edicion' and h.antes ? 'codigo'
  )
  select h.id, h.tabla, h.registro_id, h.accion, h.antes, h.despues, h.en, pr.nombre,
         case when h.tabla = 'plan_cuentas' then coalesce(_plan_cambio_nombre(h.id, h.registro_id), h.antes->>'nombre')
              else substr(h.registro_id, strpos(h.registro_id, '|') + 1) end,
         (h.tabla = 'plan_cuentas' or h.accion = 'edicion') and _plan_cambio_es_ultimo(h.id, h.tabla, h.registro_id)
  from historial_cambios h
  left join profiles pr on pr.id = h.usuario
  where h.tabla in ('plan_cuentas', 'tablero_comportamiento')
    and (p_codigo is null or (h.tabla = 'plan_cuentas' and h.registro_id in (select c from codigos)))
  order by h.id desc
  limit least(greatest(coalesce(p_limite, 100), 1), 500);
end $$;

-- Vuelve atrás el último cambio de una cuenta o de una línea, con las mismas reglas. Queda como un cambio más.
create or replace function public.plan_cuentas_deshacer(p_cambio bigint)
returns void language plpgsql security definer set search_path = public as $$
declare
  h historial_cambios;
  v plan_cuentas;
  a jsonb;
  p jsonb;
begin
  perform _plan_cuenta_tomar(null);
  select * into h from historial_cambios where id = p_cambio and tabla in ('plan_cuentas', 'tablero_comportamiento');
  if not found then raise exception 'Ese cambio ya no está en el historial.'; end if;
  if not _plan_cambio_es_ultimo(h.id, h.tabla, h.registro_id) then
    raise exception 'Después de ese cambio hubo otro. Deshacé primero el último.';
  end if;
  a := h.antes;

  if h.tabla = 'tablero_comportamiento' then
    if h.accion <> 'edicion' then raise exception 'Ese cambio no se puede deshacer.'; end if;
    perform tablero_comportamiento_guardar(split_part(h.registro_id, '|', 1), substr(h.registro_id, strpos(h.registro_id, '|') + 1), a->>'comportamiento');
    return;
  end if;

  if h.accion = 'alta' then
    perform plan_cuenta_borrar(h.registro_id);
    return;
  elsif h.accion = 'baja' then
    v := jsonb_populate_record(null::plan_cuentas, a);
    perform _plan_cuenta_grupo(v.padre, v.nivel);
    v.nombre := _plan_cuenta_nombre(v.nombre, v.padre, null);
    insert into plan_cuentas select v.*;
  elsif a ? 'codigo' then
    -- Se había movido: vuelve a su lugar y a su número.
    v := _plan_cuenta_tomar(h.registro_id);
    perform _plan_cuenta_exigir_sin_uso(v, 'mover');
    perform _plan_cuenta_grupo(a->>'padre', 4);
    perform _plan_cuenta_nombre(v.nombre, a->>'padre', v.codigo);
    v := jsonb_populate_record(v, a);
    update plan_cuentas set codigo = v.codigo, padre = v.padre, tipo = v.tipo, uso_gastos = v.uso_gastos where codigo = h.registro_id;
  elsif a ? 'activa' then
    if (a->>'activa')::boolean then
      perform plan_cuenta_encender(h.registro_id);
      -- Lo que había pasado a otra cuenta vuelve, si nadie lo cambió mientras tanto.
      p := h.despues->'pasa_a';
      update gastos_fudo_equivalencias set cuenta = h.registro_id, actualizado_por = auth.uid(), updated_at = now()
        where cuenta = p->>'cuenta' and p->'reglas' ? etiqueta;
      update gastos_recurrentes set cuenta = h.registro_id where cuenta = p->>'cuenta' and p->'repite' ? id::text;
      update proveedores set cuenta = h.registro_id where cuenta = p->>'cuenta' and p->'proveedores' ? id::text;
    else
      perform plan_cuenta_apagar(h.registro_id);
    end if;
  else
    v := jsonb_populate_record(_plan_cuenta_tomar(h.registro_id), a);
    update plan_cuentas set nombre = _plan_cuenta_nombre(v.nombre, v.padre, v.codigo), incluye = v.incluye, incluye_propuesto = v.incluye_propuesto,
      tablero_locales = v.tablero_locales, tablero_fabrica = v.tablero_fabrica
    where codigo = h.registro_id;
  end if;
  perform _plan_cuentas_acomodar();
end $$;

do $$
declare f text;
begin
  foreach f in array array['_plan_cuentas_historial()', '_plan_cuentas_acomodar()', '_plan_cuentas_codigo_nuevo(text)', '_plan_cuenta_uso(text)',
    '_plan_cuenta_tomar(text)', '_plan_cuenta_exigir_sin_uso(plan_cuentas, text)', '_plan_cuenta_nombre(text, text, text)',
    '_plan_cuenta_linea(text, text)', '_plan_cuenta_uso_gastos(text, boolean)', '_plan_cuenta_grupo(text, int)',
    '_plan_cambio_es_ultimo(bigint, text, text)', '_plan_cambio_nombre(bigint, text)'] loop
    execute format('revoke execute on function public.%s from public, anon, authenticated', f);
  end loop;
  foreach f in array array['plan_cuenta_uso(text)', 'plan_cuenta_guardar(text, jsonb)', 'plan_cuenta_apagar(text, text)', 'plan_cuenta_encender(text)',
    'plan_cuenta_mover(text, text)', 'plan_cuenta_borrar(text)', 'tablero_comportamiento_guardar(text, text, text)', 'plan_cuentas_deshacer(bigint)',
    'plan_cuentas_cambios(text, int)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ---------------------------------------------------------------------------- 9. quién la puede elegir

-- Una apagada no se elige: ni en un gasto, ni en una regla de Fudo, ni en un gasto que se repite, ni en un proveedor.
create or replace function public._gastos_cuenta_valida(p_cuenta text)
returns boolean language sql stable set search_path = public as $$
  select exists (select 1 from plan_cuentas where codigo = p_cuenta and imputable and activa and uso_gastos is not null);
$$;

-- Un aporte o un préstamo tampoco va a una cuenta apagada.
CREATE OR REPLACE FUNCTION public.ingresos_registrar(p_fecha date, p_destino uuid, p_importe numeric, p_cuenta text, p_motivo text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_fecha date := coalesce(p_fecha, _hoy_ar());
  v_d     cajas%rowtype;
  v_pc    plan_cuentas%rowtype;
  v_id    uuid;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para registrar ingresos.';
  end if;
  if p_destino is null then
    raise exception 'Elegí en qué cuenta entra la plata.';
  end if;
  if p_importe is null or p_importe <= 0 then
    raise exception 'El importe tiene que ser mayor que cero.';
  end if;
  if v_fecha > _hoy_ar() then
    raise exception 'La fecha no puede ser posterior a hoy.';
  end if;
  select * into v_pc from plan_cuentas where codigo = p_cuenta;
  if not found then
    raise exception 'Elegí de dónde viene la plata (la cuenta del plan).';
  end if;
  if not v_pc.imputable or v_pc.tipo not in ('Patrimonial · Pasivo', 'Patrimonio neto') then
    raise exception 'Un ingreso va a una cuenta de Pasivo o de Patrimonio neto (por ejemplo, Capital y aportes o Préstamos), no a %.', v_pc.nombre;
  end if;
  if not v_pc.activa then
    raise exception '«%» está apagada en el plan de cuentas. Elegí otra.', v_pc.nombre;
  end if;
  v_d := _cuenta_con_saldo(p_destino, v_fecha);
  if v_d.tipo = 'tarjeta' then
    raise exception 'A una tarjeta no entra un ingreso: elegí un banco, una caja o Mercado Pago.';
  end if;

  insert into movimientos_cuentas (fecha, cuenta_origen, cuenta_destino, importe, tipo, motivo, cuenta)
  values (v_fecha, null, p_destino, round(p_importe, 2), 'ingreso', nullif(btrim(p_motivo), ''), p_cuenta)
  returning id into v_id;
  return v_id;
end;
$function$;

-- ---------------------------------------------------------------------------- 10. el rubro y la categoría se leen del plan

create or replace view public.v_gastos_todos as
 SELECT g.id,
    g.fecha,
    g.local,
    coalesce(cu.rubro_gasto, g.rubro) as rubro,
    coalesce(cu.categoria_gasto, g.categoria) as categoria,
    g.proveedor_id,
    g.monto,
    g.forma_pago,
    g.estado,
    g.observaciones,
    g.created_at,
    g.origen,
    g.fecha_vencimiento,
    g.fudo_id,
    g.fudo_categoria,
    g.fudo_proveedor,
    g.fudo_estado,
    g.fudo_revisar,
    g.fudo_sincronizado_en,
    g.recurrente_id,
    g.periodo,
    g.a_confirmar,
    pr.nombre AS proveedor_nombre,
    pc.nombre AS creado_por_nombre,
    f.id AS factura_id,
    f.numero AS factura_numero,
    ped.numero AS factura_pedido_numero,
    ((
        CASE
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END)::numeric * COALESCE(pg.pagado, (0)::numeric)) AS pagado,
    GREATEST((g.monto - ((
        CASE
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END)::numeric * COALESCE(pg.pagado, (0)::numeric))), (0)::numeric) AS saldo,
    COALESCE(pg.pagos, (0)::bigint) AS pagos,
    COALESCE(adj.adjuntos, (0)::bigint) AS adjuntos,
    ((g.estado = ANY (ARRAY['Pendiente de pago'::text, 'Parcial'::text])) AND (g.fecha_vencimiento < CURRENT_DATE) AND (g.comprobante_tipo IS DISTINCT FROM 'NC'::text) AND ((cu.uso_gastos IS NULL) OR (cu.uso_gastos <> ALL (ARRAY['compra_interna'::text, 'solo_iva'::text])))) AS vencido,
    up.fecha AS fecha_pago,
    up.caja,
    up.comprobante_url,
    up.forma_pago AS ultimo_pago_forma,
    pp.nombre AS pagado_por_nombre,
    g.fudo_descripcion,
    g.cuenta,
    cu.nombre AS cuenta_nombre,
    cu.uso_gastos,
    g.cuenta_automatica,
    g.comprobante_tipo,
    g.comprobante_numero,
    g.comprobante_motivo,
    g.sin_proveedor_motivo,
    g.neto,
    g.iva_21,
    g.iva_10_5,
    g.iva_27,
    g.percep_iva,
    g.percep_iibb,
    g.otros_impuestos,
    g.anulado_en,
    g.anulado_motivo,
    pa.nombre AS anulado_por_nombre,
    g.en_espera,
        CASE
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END AS signo,
    COALESCE(co.costo, (0)::numeric) AS costo,
    COALESCE(rep.reparto, '[]'::jsonb) AS reparto,
    COALESCE(ven.vencimientos, '[]'::jsonb) AS vencimientos,
    g.fudo_espera,
    g.revisar_cuenta
   FROM (((((((((((((gastos g
     LEFT JOIN plan_cuentas cu ON ((cu.codigo = g.cuenta)))
     LEFT JOIN proveedores pr ON ((pr.id = g.proveedor_id)))
     LEFT JOIN profiles pc ON ((pc.id = g.created_by)))
     LEFT JOIN profiles pa ON ((pa.id = g.anulado_por)))
     LEFT JOIN compras_facturas f ON ((f.gasto_id = g.id)))
     LEFT JOIN compras_pedidos ped ON ((ped.id = f.pedido_id)))
     LEFT JOIN LATERAL ( SELECT sum(a.monto) AS pagado,
            count(*) AS pagos
           FROM (gastos_pagos a
             JOIN pagos p ON ((p.id = a.pago_id)))
          WHERE ((a.gasto_id = g.id) AND (p.anulado_en IS NULL))) pg ON (true))
     LEFT JOIN LATERAL ( SELECT p.fecha,
            c.nombre AS caja,
            p.comprobante_url,
            p.forma_pago,
            p.registrado_por
           FROM ((gastos_pagos a
             JOIN pagos p ON ((p.id = a.pago_id)))
             LEFT JOIN cajas c ON ((c.id = p.cuenta_id)))
          WHERE ((a.gasto_id = g.id) AND (p.anulado_en IS NULL))
          ORDER BY p.fecha DESC, p.created_at DESC
         LIMIT 1) up ON (true))
     LEFT JOIN profiles pp ON ((pp.id = up.registrado_por)))
     LEFT JOIN LATERAL ( SELECT count(*) AS adjuntos
           FROM gastos_adjuntos a
          WHERE (a.gasto_id = g.id)) adj ON (true))
     LEFT JOIN LATERAL ( SELECT sum(c.costo) AS costo
           FROM v_gastos_costo_unidad c
          WHERE (c.gasto_id = g.id)) co ON (true))
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) ORDER BY r.unidad) AS reparto
           FROM gastos_reparto r
          WHERE (r.gasto_id = g.id)) rep ON (true))
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) ORDER BY v.nro) AS vencimientos
           FROM gastos_vencimientos v
          WHERE (v.gasto_id = g.id)) ven ON (true))
  WHERE _gastos_ver();

create or replace view public.v_gastos_costo_unidad with (security_invoker = true) as
 SELECT g.id AS gasto_id,
    g.fecha,
    COALESCE(g.periodo, to_char((g.fecha)::timestamp without time zone, 'YYYY-MM'::text)) AS periodo,
    u.unidad,
    g.cuenta,
    coalesce(cu.categoria_gasto, g.categoria) as categoria,
    cu.uso_gastos,
    round((((
        CASE
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END)::numeric *
        CASE
            WHEN ((g.neto IS NOT NULL) AND _gastos_unidad_ri(u.unidad)) THEN (g.neto + COALESCE(g.otros_impuestos, (0)::numeric))
            ELSE g.monto
        END) * u.fraccion), 2) AS costo
   FROM ((gastos g
     LEFT JOIN plan_cuentas cu ON ((cu.codigo = g.cuenta)))
     CROSS JOIN LATERAL ( SELECT r.unidad,
            COALESCE((r.porcentaje / (100)::numeric), (r.importe / NULLIF(g.monto, (0)::numeric))) AS fraccion
           FROM gastos_reparto r
          WHERE (r.gasto_id = g.id)
        UNION ALL
         SELECT g.local,
            (1)::numeric AS "numeric"
          WHERE (NOT (EXISTS ( SELECT 1
                   FROM gastos_reparto r
                  WHERE (r.gasto_id = g.id))))) u)
  WHERE ((g.estado <> 'Anulado'::text) AND (NOT g.en_espera));

-- Al renombrar un rubro, Fudo no tiene que repasar todos sus gastos: la copia que guarda cada gasto ya no se muestra.
CREATE OR REPLACE FUNCTION public._gastos_fudo_sin_cambios(p_local text, p_items jsonb)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with items as materialized (
    select i, i->>'fudo_id' as fudo_id, count(*) over (partition by i->>'fudo_id') as veces,
           case when jsonb_typeof(i->'pagos') = 'array' then i->'pagos' end as pagos
    from jsonb_array_elements(p_items) i
  ), cerrados as materialized (
    select periodo from periodos where estado = 'cerrado'
  )
  select coalesce(array_agg(it.fudo_id), '{}')
  from items it
  join gastos g on g.local = p_local and g.fudo_id = it.fudo_id
  -- Lo pagado y los pagos vigentes, como los ven _gasto_pagado y _gastos_fudo_pagos.
  cross join lateral (
    select coalesce(sum(a.monto), 0) * case when g.comprobante_tipo = 'NC' then -1 else 1 end as pagado,
           count(*) filter (where p.origen = 'app') as de_app,
           coalesce(array_agg(coalesce(p.fudo_payment_id, '-') || ' ' || p.fecha::text || ' ' || trim_scale(p.importe)::text order by p.fudo_payment_id, p.fecha), '{}') as lista
    from gastos_pagos a join pagos p on p.id = a.pago_id
    where a.gasto_id = g.id and p.anulado_en is null
  ) pagos
  where it.veces = 1
    -- Nada pendiente de una corrida anterior.
    and not g.en_espera and g.fudo_espera is null and not g.fudo_revisar
    -- Fudo dice lo mismo.
    and it.i->'monto' = to_jsonb(g.monto) and g.monto > 0
    and it.i->>'fecha' = g.fecha::text
    and g.fudo_descripcion is not distinct from nullif(btrim(it.i->>'descripcion'), '')
    and g.fudo_categoria is not distinct from nullif(btrim(it.i->>'categoria'), '')
    and g.fudo_proveedor is not distinct from nullif(btrim(it.i->>'proveedor'), '')
    and g.fudo_estado is not distinct from it.i->>'estado'
    and case it.i->'cancelado'
      -- Cancelado: ya está anulado y no tiene pagos hechos en la app.
      when 'true' then g.estado = 'Anulado' and pagos.de_app = 0
      when 'false' then
        g.estado = case when pagos.pagado >= g.monto then 'Pagado' when pagos.pagado > 0 then 'Parcial' else 'Pendiente de pago' end
        and case when pagos.de_app > 0
          -- Pagado en la app: solo se avisa si Fudo bajó el monto por debajo de lo pagado.
          then pagos.pagado <= g.monto
          -- Los mismos pagos de Fudo, con la misma fecha y el mismo importe: ni falta, ni sobra, ni cambió ninguno. Uno sin
          -- fecha o sin un monto mayor que cero da '?', que no coincide con nada.
          else it.pagos is not null and pagos.lista = (
            select coalesce(array_agg(coalesce(case when jsonb_typeof(x->'monto') = 'number' and x->'monto' > '0' then (x->>'id') || ' ' || (x->>'fecha') || ' ' || trim_scale(round((x->>'monto')::numeric, 2))::text end, '?')
                                      order by x->>'id', x->>'fecha'), '{}')
            from jsonb_array_elements(it.pagos) x)
        end
      else false
    end
    -- En un mes abierto, cada corrida también completa o corrige esto (vencimiento de Fudo y triggers de gastos).
    and (_gasto_periodo(g.periodo, g.fecha) in (select periodo from cerrados)
      or (not g.revisar_cuenta
        and (g.fecha_vencimiento is not null or it.i->>'vencimiento' is null)
        and (g.cuenta is not null or not g.cuenta_automatica)
        and not exists (
          select 1 from gastos_vencimientos v
          where v.gasto_id = g.id
            and (v.importe <> g.monto
                 or v.fecha is distinct from case when g.comprobante_tipo = 'NC' then g.fecha else g.fecha_vencimiento end)
            and not exists (select 1 from gastos_vencimientos o where o.gasto_id = g.id and o.id <> v.id))));
$function$;
