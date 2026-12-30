-- ============================================================================
-- Arreglos del QA del plan de cuentas (30-12).
--
-- 1. Con la misma cuenta (o línea del Resumen) abierta en dos pestañas, la que guarda última no pisa a la otra: la pantalla
--    manda lo que se veía al abrir (p_visto) y, si ya no es así, se rechaza. Sin p_visto anda como antes.
-- 2. El historial ofrece «Deshacer» solo si se puede: pasa por las mismas reglas que plan_cuentas_deshacer().
-- 3. El aviso de una cuenta apagada la nombra y dice que está apagada.
-- 4. Un ingreso es un aporte (Capital y aportes) o un préstamo (cualquier cuenta de Deudas financieras, 2.4). La base
--    aceptaba cualquier cuenta de Pasivo o Patrimonio neto. El mismo criterio está en esCuentaDeIngreso (lib/gastos/formas.ts).
--
-- Escenarios: docs/gastos/escenarios-plan-avisos.sql. Reversión: docs/gastos/down/20261231170000_plan_cuentas_avisos.sql
-- ============================================================================

-- ---------------------------------------------------------------------------- 1. no pisar lo que cambió otro

-- Cambian de parámetros: se borran las de antes para que no queden dos con el mismo nombre.
drop function if exists public._plan_cuenta_tomar(text);
drop function if exists public.plan_cuenta_guardar(text, jsonb);
drop function if exists public.plan_cuenta_apagar(text, text);
drop function if exists public.plan_cuenta_encender(text);
drop function if exists public.plan_cuenta_mover(text, text);
drop function if exists public.plan_cuenta_borrar(text);
drop function if exists public.tablero_comportamiento_guardar(text, text, text);

CREATE OR REPLACE FUNCTION public._plan_cuenta_tomar(p_codigo text, p_visto jsonb DEFAULT NULL::jsonb)
 RETURNS plan_cuentas
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v plan_cuentas;
begin
  if not _plan_cuentas_editar() then raise exception 'No tenés permiso para editar el plan de cuentas.'; end if;
  perform pg_advisory_xact_lock(hashtext('plan_cuentas'));
  perform set_config('app.plan_detalle', '', true);
  if p_codigo is not null then
    select * into v from plan_cuentas where codigo = p_codigo;
    if not found then raise exception 'Esa cuenta ya no existe. Recargá la página.'; end if;
    if p_visto is not null and not to_jsonb(v) @> p_visto then
      raise exception 'Alguien cambió «%» mientras la tenías abierta. No se guardó nada: cerrá la ventana y volvé a abrirla para ver cómo quedó.', v.nombre;
    end if;
  end if;
  return v;
end $function$;

CREATE OR REPLACE FUNCTION public.plan_cuenta_guardar(p_codigo text, p_datos jsonb, p_visto jsonb DEFAULT NULL::jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v       plan_cuentas := _plan_cuenta_tomar(p_codigo, p_visto);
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
end $function$;

CREATE OR REPLACE FUNCTION public.plan_cuenta_apagar(p_codigo text, p_pasa_a text DEFAULT NULL::text, p_visto jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v     plan_cuentas := _plan_cuenta_tomar(p_codigo, p_visto);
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
end $function$;

CREATE OR REPLACE FUNCTION public.plan_cuenta_encender(p_codigo text, p_visto jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform _plan_cuenta_tomar(p_codigo, p_visto);
  update plan_cuentas set activa = true where codigo = p_codigo and not activa;
end $function$;

CREATE OR REPLACE FUNCTION public.plan_cuenta_mover(p_codigo text, p_padre text, p_visto jsonb DEFAULT NULL::jsonb)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v     plan_cuentas := _plan_cuenta_tomar(p_codigo, p_visto);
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
end $function$;

CREATE OR REPLACE FUNCTION public.plan_cuenta_borrar(p_codigo text, p_visto jsonb DEFAULT NULL::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v plan_cuentas := _plan_cuenta_tomar(p_codigo, p_visto);
begin
  if v.nivel < 3 then raise exception 'Los grupos grandes y los rubros no se borran.'; end if;
  if exists (select 1 from plan_cuentas where padre = p_codigo) then
    raise exception '«%» tiene cuentas adentro: borralas o movelas primero.', v.nombre;
  end if;
  perform _plan_cuenta_exigir_sin_uso(v, 'borrar');
  delete from plan_cuentas where codigo = p_codigo;
  perform _plan_cuentas_acomodar();
end $function$;

CREATE OR REPLACE FUNCTION public.tablero_comportamiento_guardar(p_tablero text, p_agrupacion text, p_comportamiento text, p_visto text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_hoy text;
begin
  perform _plan_cuenta_tomar(null);
  if p_comportamiento is null or p_comportamiento not in ('variable', 'fijo', 'fuera') then
    raise exception 'Elegí si es variable, fijo o queda afuera.';
  end if;
  if p_agrupacion = '—' or p_agrupacion like 'Ventas%' or p_agrupacion like 'No va %' then
    raise exception 'Esa línea siempre queda afuera del resultado.';
  end if;
  select comportamiento into v_hoy from tablero_comportamiento where tablero = p_tablero and agrupacion = p_agrupacion;
  if p_visto is not null and v_hoy is distinct from p_visto and v_hoy is not null then
    raise exception 'Alguien cambió esa línea mientras la mirabas: ahora %. No se guardó nada. Si igual la querés cambiar, elegila de nuevo.',
      case v_hoy when 'variable' then 'es gasto variable' when 'fijo' then 'es gasto fijo' else 'queda afuera' end;
  end if;
  update tablero_comportamiento set comportamiento = p_comportamiento where tablero = p_tablero and agrupacion = p_agrupacion;
  if not found then raise exception 'Esa línea ya no existe. Recargá la página.'; end if;
end $function$;

revoke execute on function public._plan_cuenta_tomar(text, jsonb) from public, anon, authenticated;
revoke execute on function public.plan_cuenta_guardar(text, jsonb, jsonb) from public, anon;
grant execute on function public.plan_cuenta_guardar(text, jsonb, jsonb) to authenticated;
revoke execute on function public.plan_cuenta_apagar(text, text, jsonb) from public, anon;
grant execute on function public.plan_cuenta_apagar(text, text, jsonb) to authenticated;
revoke execute on function public.plan_cuenta_encender(text, jsonb) from public, anon;
grant execute on function public.plan_cuenta_encender(text, jsonb) to authenticated;
revoke execute on function public.plan_cuenta_mover(text, text, jsonb) from public, anon;
grant execute on function public.plan_cuenta_mover(text, text, jsonb) to authenticated;
revoke execute on function public.plan_cuenta_borrar(text, jsonb) from public, anon;
grant execute on function public.plan_cuenta_borrar(text, jsonb) to authenticated;
revoke execute on function public.tablero_comportamiento_guardar(text, text, text, text) from public, anon;
grant execute on function public.tablero_comportamiento_guardar(text, text, text, text) to authenticated;

-- ---------------------------------------------------------------------------- 2. deshacer, solo si se puede

-- Las mismas reglas que plan_cuentas_deshacer(), sin cambiar nada: si alguna rechaza, no se ofrece.
create or replace function public._plan_cambio_se_deshace(h historial_cambios)
returns boolean language plpgsql stable security definer set search_path = public as $$
declare
  a jsonb := h.antes;
  v plan_cuentas;
  u jsonb;
begin
  if not _plan_cambio_es_ultimo(h.id, h.tabla, h.registro_id) then return false; end if;
  if h.tabla = 'tablero_comportamiento' then
    return h.accion = 'edicion' and a ? 'comportamiento' and exists (select 1 from tablero_comportamiento t where t.tablero || '|' || t.agrupacion = h.registro_id);
  end if;

  if h.accion = 'baja' then
    v := jsonb_populate_record(null::plan_cuentas, a);
    perform _plan_cuenta_grupo(v.padre, v.nivel);
    perform _plan_cuenta_nombre(v.nombre, v.padre, null);
    return true;
  end if;

  select * into v from plan_cuentas where codigo = h.registro_id;
  if not found then return false; end if;
  if h.accion = 'alta' then
    if v.nivel < 3 or exists (select 1 from plan_cuentas where padre = v.codigo) then return false; end if;
    perform _plan_cuenta_exigir_sin_uso(v, 'borrar');
  elsif a ? 'codigo' then
    perform _plan_cuenta_exigir_sin_uso(v, 'mover');
    perform _plan_cuenta_grupo(a->>'padre', 4);
    perform _plan_cuenta_nombre(v.nombre, a->>'padre', v.codigo);
  elsif a ? 'activa' then
    -- Volver a apagar una que ya usan reglas, gastos que se repiten o proveedores pide a dónde pasan: eso va en «Apagar».
    if not (a->>'activa')::boolean then
      u := _plan_cuenta_uso(v.codigo);
      return not (u->>'fija')::boolean and (u->>'reglas')::int + (u->>'repite')::int + (u->>'proveedores')::int = 0;
    end if;
  else
    v := jsonb_populate_record(v, a);
    perform _plan_cuenta_nombre(v.nombre, v.padre, v.codigo);
  end if;
  return true;
exception when raise_exception then
  return false;
end $$;
revoke execute on function public._plan_cambio_se_deshace(historial_cambios) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.plan_cuentas_cambios(p_codigo text DEFAULT NULL::text, p_limite integer DEFAULT 100)
 RETURNS TABLE(id bigint, tabla text, registro text, accion text, antes jsonb, despues jsonb, en timestamp with time zone, persona text, nombre text, se_deshace boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
         _plan_cambio_se_deshace(h)
  from historial_cambios h
  left join profiles pr on pr.id = h.usuario
  where h.tabla in ('plan_cuentas', 'tablero_comportamiento')
    and (p_codigo is null or (h.tabla = 'plan_cuentas' and h.registro_id in (select c from codigos)))
  order by h.id desc
  limit least(greatest(coalesce(p_limite, 100), 1), 500);
end $function$;

-- ---------------------------------------------------------------------------- 3. el aviso de una cuenta apagada

create or replace function public._gastos_cuenta_rechazo(p_cuenta text)
returns text language sql stable set search_path = public as $$
  select coalesce(
    (select case when imputable and uso_gastos is not null and not activa then '«' || nombre || '» está apagada en el plan de cuentas. Elegí otra.'
                 else '«' || nombre || '» no se usa en Gastos. Elegí otra.' end
     from plan_cuentas where codigo = p_cuenta),
    'La cuenta ' || p_cuenta || ' no se usa en Gastos. Elegí otra.');
$$;
revoke execute on function public._gastos_cuenta_rechazo(text) from public, anon;
grant execute on function public._gastos_cuenta_rechazo(text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public._gastos_cuenta()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_plan plan_cuentas%rowtype;
  v_eq   text;
begin
  if new.cuenta is null and tg_op = 'INSERT' and new.origen = 'factura' then
    new.cuenta := coalesce((select valor #>> '{}' from compras_config where clave = 'gasto.cuenta'), '5.1.01.01');
  end if;

  if tg_op = 'UPDATE' and new.cuenta is distinct from old.cuenta then
    -- La cambió una persona, salvo que venga de guardar una equivalencia.
    new.cuenta_automatica := new.cuenta is not null and coalesce(current_setting('gastos.por_equivalencia', true), '') = 'on';
  end if;

  -- Fudo: lo que no se clasificó a mano toma la equivalencia de lo que dice Fudo.
  if new.origen = 'fudo' and (new.cuenta is null or new.cuenta_automatica)
     and (tg_op = 'INSERT' or new.fudo_categoria is distinct from old.fudo_categoria
          or new.fudo_proveedor is distinct from old.fudo_proveedor) then
    select e.cuenta into v_eq
    from gastos_fudo_equivalencias e
    where e.etiqueta = _gastos_fudo_etiqueta(new.fudo_categoria, new.fudo_proveedor)
      and _gastos_cuenta_valida(e.cuenta);
    new.cuenta := v_eq;
    new.cuenta_automatica := v_eq is not null;
  end if;

  if new.cuenta is null then
    new.rubro := null;
    new.categoria := null;
    new.cuenta_automatica := false;
    return new;
  end if;
  -- Solo se valida al elegirla: un gasto viejo sigue editable aunque su cuenta
  -- deje de usarse en Gastos en una versión nueva del plan.
  if (tg_op = 'INSERT' or new.cuenta is distinct from old.cuenta) and not _gastos_cuenta_valida(new.cuenta) then
    raise exception '%', _gastos_cuenta_rechazo(new.cuenta);
  end if;
  select * into v_plan from plan_cuentas where codigo = new.cuenta;
  new.rubro := v_plan.rubro_gasto;
  new.categoria := v_plan.categoria_gasto;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_fudo_equivalencia_guardar(p_texto text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_etiqueta text := _gastos_fudo_etiqueta(p_texto, null);
  v_cuenta   text := nullif(btrim(p_cuenta), '');
  v_n        integer;
begin
  if not _gastos_clasificar() then
    raise exception 'No tenés permiso para clasificar los gastos de Fudo.';
  end if;
  if v_etiqueta is null then
    raise exception 'Falta lo que dice Fudo.';
  end if;
  perform set_config('gastos.por_equivalencia', 'on', true);

  if v_cuenta is null then
    delete from gastos_fudo_equivalencias where etiqueta = v_etiqueta;
    update gastos set cuenta = null
      where origen = 'fudo' and cuenta_automatica
        and _gastos_fudo_etiqueta(fudo_categoria, fudo_proveedor) = v_etiqueta
        and (en_espera or not _periodo_cerrado(_gasto_periodo(periodo, fecha)));
    get diagnostics v_n = row_count;
  else
    if not _gastos_cuenta_valida(v_cuenta) then
      raise exception '%', _gastos_cuenta_rechazo(v_cuenta);
    end if;
    insert into gastos_fudo_equivalencias (etiqueta, texto, cuenta, actualizado_por)
    values (v_etiqueta, btrim(p_texto), v_cuenta, auth.uid())
    on conflict (etiqueta) do update
      set cuenta = excluded.cuenta, actualizado_por = excluded.actualizado_por, updated_at = now();
    update gastos set cuenta = v_cuenta
      where origen = 'fudo' and (cuenta is null or cuenta_automatica) and cuenta is distinct from v_cuenta
        and _gastos_fudo_etiqueta(fudo_categoria, fudo_proveedor) = v_etiqueta
        and (en_espera or not _periodo_cerrado(_gasto_periodo(periodo, fecha)));
    get diagnostics v_n = row_count;
  end if;

  perform set_config('gastos.por_equivalencia', '', true);
  return v_n;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_recurrente_guardar(p_id uuid DEFAULT NULL::uuid, p_nombre text DEFAULT NULL::text, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_monto_variable boolean DEFAULT false, p_forma_pago text DEFAULT NULL::text, p_vence_dia integer DEFAULT NULL::integer, p_vence_mes_siguiente boolean DEFAULT false, p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_observaciones text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id     uuid;
  v_cuenta text := nullif(btrim(p_cuenta), '');
  v_sig    boolean := coalesce(p_vence_mes_siguiente, false);
  -- Lo mismo escrito de la forma anterior, solo para la vuelta atrás: «el último día + N» es «el N del mes siguiente».
  v_dia_viejo  int := case when v_sig then 31 else p_vence_dia end;
  v_dias_viejo int := case when v_sig then p_vence_dia else 0 end;
begin
  if not _gastos_config() then
    raise exception 'No tenés permiso para cargar gastos que se repiten.';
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
    raise exception '%', _gastos_cuenta_rechazo(v_cuenta);
  end if;
  if p_monto is null or p_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a 0.';
  end if;
  if nullif(btrim(p_forma_pago), '') is null then
    raise exception 'Elegí la forma de pago.';
  end if;
  -- Al editar, la forma que ya tenía se acepta aunque ahora esté apagada.
  if not exists (select 1 from gastos_recurrentes where id = p_id and forma_pago = btrim(p_forma_pago)) then
    perform _forma_pago_exigir_activa(p_forma_pago);
  end if;
  if p_vence_dia is null or p_vence_dia not between 1 and 31 then
    raise exception 'El día en que vence va del 1 al 31.';
  end if;
  if p_desde is null then
    raise exception 'Elegí desde cuándo se repite.';
  end if;
  if p_hasta is not null and p_hasta < p_desde then
    raise exception 'La fecha de fin no puede ser antes del inicio.';
  end if;

  if p_id is null then
    insert into gastos_recurrentes (nombre, local, cuenta, proveedor_id, monto, monto_variable, forma_pago,
                                    dia_del_mes, dias_para_vencer, vence_dia, vence_mes_siguiente, desde, hasta, observaciones, creado_por)
    values (btrim(p_nombre), btrim(p_local), v_cuenta, p_proveedor_id, round(p_monto, 2),
            coalesce(p_monto_variable, false), btrim(p_forma_pago), v_dia_viejo, v_dias_viejo, p_vence_dia, v_sig, p_desde, p_hasta,
            nullif(btrim(p_observaciones), ''), auth.uid())
    returning id into v_id;
    return v_id;
  end if;

  -- Editar no toca los gastos ya generados: cambia los que vienen.
  update gastos_recurrentes
    set nombre = btrim(p_nombre), local = btrim(p_local), cuenta = v_cuenta,
        proveedor_id = p_proveedor_id, monto = round(p_monto, 2), monto_variable = coalesce(p_monto_variable, false),
        forma_pago = btrim(p_forma_pago), dia_del_mes = v_dia_viejo, dias_para_vencer = v_dias_viejo,
        vence_dia = p_vence_dia, vence_mes_siguiente = v_sig,
        desde = p_desde, hasta = p_hasta, observaciones = nullif(btrim(p_observaciones), ''), updated_at = now()
    where id = p_id
    returning id into v_id;
  if v_id is null then
    raise exception 'No encontramos ese gasto que se repite. Recargá la página.';
  end if;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.proveedores_guardar(p_id uuid DEFAULT NULL::uuid, p_datos jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  if not _proveedores_gestionar() then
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
      raise exception '%', _gastos_cuenta_rechazo(v_cuenta);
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
$function$;

CREATE OR REPLACE FUNCTION public.proveedores_alta_rapida(p_nombre text DEFAULT NULL::text, p_cuit text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_tipo text DEFAULT 'proveedor'::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_nombre text := btrim(coalesce(p_nombre, ''));
  v_cuit   text := public._cuit_normalizar(p_cuit);
  v_tipo   text := coalesce(nullif(btrim(p_tipo), ''), 'proveedor');
  v_id     uuid;
  v_otro   record;
begin
  if not (es_admin() or tiene_permiso('pantalla:gastos') or tiene_permiso('pantalla:proveedores')) then
    raise exception 'No tenés permiso para dar de alta proveedores.';
  end if;
  if v_tipo not in ('proveedor', 'nomina') then raise exception 'El tipo tiene que ser proveedor o nómina.'; end if;
  if v_nombre = '' then
    raise exception '%', case when v_tipo = 'nomina' then 'Falta el nombre del empleado.' else 'Falta el nombre del proveedor.' end;
  end if;
  -- Un empleado (nómina) puede no tener CUIT; si lo tiene, se valida igual.
  if v_cuit is null and v_tipo = 'proveedor' then raise exception 'Falta el CUIT del proveedor.'; end if;
  if v_cuit is not null and not public._cuit_valido(v_cuit) then raise exception 'El CUIT % no es válido.', p_cuit; end if;
  if v_cuit is not null and exists (select 1 from proveedores where estado = 'activo' and public._cuit_normalizar(cuit) = v_cuit) then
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
    raise exception '%', _gastos_cuenta_rechazo(btrim(p_cuenta));
  end if;

  insert into proveedores (nombre, cuit, cuenta, a_revisar, estado, tipo)
  values (v_nombre,
          case when v_cuit is null then null else substr(v_cuit, 1, 2) || '-' || substr(v_cuit, 3, 8) || '-' || substr(v_cuit, 11, 1) end,
          nullif(btrim(coalesce(p_cuenta, '')), ''), v_tipo = 'proveedor', 'activo', v_tipo)
  returning id into v_id;
  return v_id;
end;
$function$;

-- ---------------------------------------------------------------------------- 4. a qué cuentas va un ingreso

create or replace function public._plan_cuenta_es_ingreso(p plan_cuentas)
returns boolean language sql immutable set search_path = public as $$
  select p.imputable and (p.codigo = '3.2.01.01' or p.codigo like '2.4.%');
$$;
revoke execute on function public._plan_cuenta_es_ingreso(plan_cuentas) from public, anon, authenticated;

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
  if not _plan_cuenta_es_ingreso(v_pc) then
    raise exception 'Un ingreso es un aporte o un préstamo: elegí Capital y aportes o una cuenta de Deudas financieras, no %.', v_pc.nombre;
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
