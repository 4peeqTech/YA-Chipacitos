-- T11: aplica en producción la configuración leída de QA (temporal config_datos). Va dentro de la transacción que
-- arma scripts/salida-2026-12.sh; lo que hace queda en config_cambios. Reglas: scripts/config-qa-a-prod.mjs.

-- Como en apertura.sql: guardar equivalencias y vínculos pide permiso, así que quedan a nombre de Marcos (Admin).
select set_config('request.jwt.claims', json_build_object('sub', pr.id, 'role', 'authenticated')::text, true)
from public.profiles pr
where pr.nombre = 'Marcos Acosta' and pr.rol = 'admin' and pr.estado = 'activo';

-- El proveedor de producción que corresponde a un nombre de QA o de Fudo. Primero el que se llama igual; si no hay
-- (y p_solo_igual es false), el que se llama igual sin la aclaración entre paréntesis. Con dos iguales, el único
-- que se usa. n = cuántos quedaron: solo sirve si es 1.
create function pg_temp.proveedor_prod(p_nombre text, p_solo_igual boolean, out id uuid, out nombre text, out n int)
language plpgsql as $$
begin
  with cand as (
    select p.id, p.nombre, _gastos_fudo_etiqueta(null, p.nombre) = _gastos_fudo_etiqueta(null, p_nombre) as igual,
           exists (select 1 from compras_pedidos x where x.proveedor_id = p.id)
             or exists (select 1 from compras_item_proveedores x where x.proveedor_id = p.id)
             or exists (select 1 from compras_facturas x where x.proveedor_id = p.id)
             or exists (select 1 from gastos x where x.proveedor_id = p.id and x.origen <> 'fudo') as usado
    from proveedores p
    where p.estado = 'activo'
      and (_gastos_fudo_etiqueta(null, p.nombre) = _gastos_fudo_etiqueta(null, p_nombre)
           or (not p_solo_igual and _gastos_fudo_etiqueta(null, regexp_replace(p.nombre, '\s*\([^)]*\)\s*$', '')) = _gastos_fudo_etiqueta(null, p_nombre)))
  ), mejores as (select * from cand where igual = (select bool_or(igual) from cand)
  ), elegidos as (select * from mejores where usado or not exists (select 1 from mejores where usado))
  select min(e.id::text)::uuid, min(e.nombre), count(*) into id, nombre, n from elegidos e;
  if n <> 1 then id := null; nombre := null; end if;
end $$;

-- La razón social (por CUIT o nombre) y la cuenta (por nombre) de producción que corresponden a las de QA.
create function pg_temp.razon_prod(p_nombre text, p_cuit text) returns uuid language sql as $$
  select z.id from razones_sociales z
  where _cuit_normalizar(z.cuit) = _cuit_normalizar(p_cuit) or lower(btrim(z.nombre)) = lower(btrim(p_nombre))
  order by (_cuit_normalizar(z.cuit) = _cuit_normalizar(p_cuit)) desc nulls last, z.id limit 1;
$$;
create function pg_temp.caja_prod(p_nombre text) returns uuid language sql as $$
  select c.id from cajas c where lower(btrim(c.nombre)) = lower(btrim(p_nombre)) order by c.activo desc, c.id limit 1;
$$;

do $config$
declare
  d   jsonb := (select x.d from config_datos x);
  r   record;
  p   record;
  v_id uuid;
  v_n int;
begin
  if not public.es_admin() then
    raise exception 'La sesión no quedó como un Admin (¿cambió el nombre o el rol de Marcos Acosta?). No se hizo nada.';
  end if;

  -- 1. Razones sociales y su asignación a cada unidad.
  for r in select * from jsonb_to_recordset(d->'razones') x(nombre text, cuit text, condicion_iva text) loop
    if pg_temp.razon_prod(r.nombre, r.cuit) is null then
      insert into razones_sociales (nombre, cuit, condicion_iva) values (r.nombre, r.cuit, r.condicion_iva);
      insert into config_cambios (que, detalle) values ('Razón social nueva', r.nombre || ' · ' || coalesce(r.cuit, 'sin CUIT'));
    end if;
  end loop;

  -- 2. Cuentas: las que faltan, sin saldo inicial. A las que están se les completa lo vacío.
  for r in select * from jsonb_to_recordset(d->'cajas') x(nombre text, tipo text, unidad text, banco text, alias_cbu text, dia_cierre int2, razon text, razon_cuit text) loop
    v_id := pg_temp.caja_prod(r.nombre);
    if v_id is null then
      if r.unidad is not null and not exists (select 1 from locales_config l where l.sucursal = r.unidad) then
        insert into config_cambios (que, detalle) values ('OJO: cuenta sin copiar, su unidad no existe en producción', r.nombre || ' · ' || r.unidad);
        continue;
      end if;
      insert into cajas (nombre, tipo, unidad, banco, alias_cbu, dia_cierre, razon_social_id)
      values (r.nombre, r.tipo, r.unidad, r.banco, r.alias_cbu, r.dia_cierre, pg_temp.razon_prod(r.razon, r.razon_cuit));
      insert into config_cambios (que, detalle) values ('Cuenta nueva, sin saldo inicial', r.nombre || ' (' || r.tipo || ', ' || coalesce(r.unidad, 'sin unidad') || ')');
    else
      update cajas c set unidad = coalesce(c.unidad, r.unidad), banco = coalesce(c.banco, r.banco), alias_cbu = coalesce(c.alias_cbu, r.alias_cbu)
        where c.id = v_id and ((c.unidad is null and r.unidad is not null) or (c.banco is null and r.banco is not null) or (c.alias_cbu is null and r.alias_cbu is not null));
      if found then insert into config_cambios (que, detalle) values ('Cuenta completada', r.nombre); end if;
    end if;
  end loop;

  for r in select x.*, pg_temp.razon_prod(x.razon, x.razon_cuit) as razon_id, pg_temp.caja_prod(x.cuenta_local) as caja_id
             from jsonb_to_recordset(d->'locales') x(sucursal text, razon text, razon_cuit text, cuenta_local text) loop
    update locales_config l
      set razon_social_id = coalesce(l.razon_social_id, r.razon_id), cuenta_local_id = coalesce(l.cuenta_local_id, r.caja_id)
      where l.sucursal = r.sucursal
        and ((l.razon_social_id is null and r.razon_id is not null) or (l.cuenta_local_id is null and r.caja_id is not null));
    if found then
      insert into config_cambios (que, detalle) values ('Unidad con su razón social', r.sucursal || ' → ' || coalesce(r.razon, '—') || coalesce(' · cuenta ' || r.cuenta_local, ''));
    elsif not exists (select 1 from locales_config where sucursal = r.sucursal) and r.sucursal not like '%PRUEBA%' then
      insert into config_cambios (que, detalle) values ('OJO: la unidad no existe en producción', r.sucursal);
    end if;
    if (r.razon is not null and r.razon_id is null) or (r.cuenta_local is not null and r.caja_id is null) then
      insert into config_cambios (que, detalle) values ('OJO: no se encontró la razón social o la cuenta de la unidad', r.sucursal);
    end if;
  end loop;

  -- 3. A qué cuenta va cada medio de Fudo y en cuántos días. Solo los que nadie configuró todavía.
  v_n := 0;
  for r in select * from jsonb_to_recordset(d->'medios') x(local text, medio text, cuenta text, no_suma boolean, dias int2) loop
    -- Las unidades que no existen en producción ya se avisaron arriba.
    continue when not exists (select 1 from locales_config l where l.sucursal = r.local);
    v_id := pg_temp.caja_prod(r.cuenta);
    if r.cuenta is not null and v_id is null then
      insert into config_cambios (que, detalle) values ('OJO: medio de Fudo sin copiar, falta su cuenta', r.local || ' · ' || r.medio || ' · ' || r.cuenta);
      continue;
    end if;
    insert into cuentas_medios_fudo as m (local, medio, cuenta_id, no_suma, dias_acreditacion)
    values (r.local, r.medio, v_id, r.no_suma, r.dias)
    on conflict (local, medio) do update
      set cuenta_id = excluded.cuenta_id, no_suma = excluded.no_suma, dias_acreditacion = excluded.dias_acreditacion
      where m.cuenta_id is null and not m.no_suma and m.dias_acreditacion = 0
        and (excluded.cuenta_id is not null or excluded.no_suma or excluded.dias_acreditacion <> 0);
    if found then v_n := v_n + 1; end if;
  end loop;
  if v_n > 0 then insert into config_cambios (que, detalle) values ('Medios de Fudo configurados', v_n::text); end if;

  -- 4. Formas de pago que falten.
  for r in select * from jsonb_to_recordset(d->'formas') x(nombre text, tipo text, activo boolean) loop
    if not exists (select 1 from formas_pago f where lower(f.nombre) = lower(r.nombre)) then
      insert into formas_pago (nombre, tipo, activo) values (r.nombre, r.tipo, r.activo);
      insert into config_cambios (que, detalle) values ('Forma de pago nueva', r.nombre);
    end if;
  end loop;

  -- 5. Proveedores: los que faltan (quedan «a revisar») y lo vacío de los que están.
  for r in select * from jsonb_to_recordset(d->'proveedores') x(nombre text, cuit text, cuenta text, plazo_dias int, plazos_cuotas int[], tipo text) loop
    p := pg_temp.proveedor_prod(r.nombre, false);
    if p.n = 0 then
      if exists (select 1 from proveedores z where lower(btrim(z.nombre)) = lower(btrim(r.nombre))) then
        insert into config_cambios (que, detalle) values ('OJO: proveedor archivado en producción, no se copia', r.nombre);
      elsif exists (select 1 from proveedores z where z.estado = 'activo' and _cuit_normalizar(z.cuit) = _cuit_normalizar(r.cuit)) then
        insert into config_cambios (que, detalle)
        select 'OJO: proveedor sin copiar, en producción ese CUIT tiene otro nombre', r.nombre || ' · ' || z.nombre
          from proveedores z where z.estado = 'activo' and _cuit_normalizar(z.cuit) = _cuit_normalizar(r.cuit);
      else
        insert into proveedores (nombre, cuit, cuenta, plazo_dias, plazos_cuotas, tipo, a_revisar)
        values (r.nombre, r.cuit, r.cuenta, r.plazo_dias, r.plazos_cuotas, r.tipo, r.tipo = 'proveedor');
        insert into config_cambios (que, detalle) values ('Proveedor nuevo, a revisar', r.nombre);
      end if;
    elsif p.n = 1 then
      update proveedores z
        set cuenta = coalesce(z.cuenta, r.cuenta), plazo_dias = coalesce(z.plazo_dias, r.plazo_dias), plazos_cuotas = coalesce(z.plazos_cuotas, r.plazos_cuotas)
        where z.id = p.id and ((z.cuenta is null and r.cuenta is not null) or (z.plazo_dias is null and r.plazo_dias is not null) or (z.plazos_cuotas is null and r.plazos_cuotas is not null));
      if found then insert into config_cambios (que, detalle) values ('Proveedor completado', p.nombre); end if;
    else
      insert into config_cambios (que, detalle) values ('OJO: proveedor sin completar, hay más de uno posible', r.nombre || ': ' || p.n);
    end if;
  end loop;

  -- 6. Fudo: lo que dice → cuenta, y nombre → proveedor. Por las funciones de la pantalla, que también actualizan
  -- los gastos que ya llegaron. Lo que ya está resuelto en producción no se toca.
  for r in select * from jsonb_to_recordset(d->'equivalencias') x(etiqueta text, texto text, cuenta text) loop
    if not exists (select 1 from gastos_fudo_equivalencias e where e.etiqueta = r.etiqueta) then
      v_n := gastos_fudo_equivalencia_guardar(r.texto, r.cuenta);
      insert into config_cambios (que, detalle) values ('Clasificación de Fudo', r.texto || ' → ' || r.cuenta || ' (' || v_n || ' gastos)');
    end if;
  end loop;

  for r in select v.texto, v.proveedor, v.no_es, false as solo_igual, 1 as orden
             from jsonb_to_recordset(d->'vinculos') v(etiqueta text, texto text, proveedor text, no_es boolean)
           union all
           select n, n, false, true, 2 from jsonb_array_elements_text(d->'nombres') n
           order by orden, texto
  loop
    continue when exists (select 1 from gastos_fudo_proveedores v where v.etiqueta = _gastos_fudo_etiqueta(null, r.texto));
    if r.no_es then
      perform gastos_fudo_proveedor_guardar(r.texto, null, true);
      insert into config_cambios (que, detalle) values ('Nombre de Fudo que no es proveedor', r.texto);
      continue;
    end if;
    p := pg_temp.proveedor_prod(r.proveedor, r.solo_igual);
    if p.n = 1 then
      v_n := gastos_fudo_proveedor_guardar(r.texto, p.id);
      insert into config_cambios (que, detalle)
      values (case when r.orden = 1 then 'Proveedor de Fudo vinculado' else 'Proveedor de Fudo vinculado (se llama igual en producción)' end,
              r.texto || ' → ' || p.nombre || ' (' || v_n || ' gastos)');
    elsif p.n > 1 or r.orden = 1 then
      insert into config_cambios (que, detalle) values ('OJO: proveedor de Fudo sin vincular', r.texto || ': ' || p.n || ' proveedores posibles');
    end if;
  end loop;

  -- 7. Gastos de Fudo clasificados a mano en QA, por su número de Fudo. Un mes cerrado no se toca.
  with x as (select * from jsonb_to_recordset(d->'a_mano') x(local text, fudo_id text, cuenta text))
  update gastos g set cuenta = x.cuenta from x
    where g.origen = 'fudo' and g.local = x.local and g.fudo_id = x.fudo_id and g.cuenta is distinct from x.cuenta
      and (g.cuenta is null or g.cuenta_automatica) and not _periodo_cerrado(_gasto_periodo(g.periodo, g.fecha));
  get diagnostics v_n = row_count;
  if v_n > 0 then insert into config_cambios (que, detalle) values ('Gastos de Fudo clasificados a mano', v_n::text); end if;

  -- 8. Gastos que se repiten.
  for r in select * from jsonb_to_recordset(d->'recurrentes') x(nombre text, local text, proveedor text, monto numeric, monto_variable boolean,
             forma_pago text, dia_del_mes int2, dias_para_vencer int2, vence_dia int2, vence_mes_siguiente boolean, desde date, hasta date, observaciones text, cuenta text, cuenta_debito text) loop
    continue when exists (select 1 from gastos_recurrentes g where g.nombre = r.nombre and g.local = r.local);
    p := pg_temp.proveedor_prod(r.proveedor, false);
    if r.proveedor is not null and p.n <> 1 then
      insert into config_cambios (que, detalle) values ('OJO: gasto que se repite sin copiar, falta su proveedor', r.nombre || ' · ' || r.proveedor);
      continue;
    end if;
    if not exists (select 1 from locales_config l where l.sucursal = r.local) or (r.cuenta_debito is not null and pg_temp.caja_prod(r.cuenta_debito) is null) then
      insert into config_cambios (que, detalle) values ('OJO: gasto que se repite sin copiar, falta su unidad o su cuenta', r.nombre || ' · ' || r.local);
      continue;
    end if;
    -- Arranca este mes: con la fecha de QA, producción crearía como deuda los meses que ya pasaron.
    r.desde := greatest(r.desde, date_trunc('month', now() at time zone 'America/Argentina/Buenos_Aires')::date);
    continue when r.hasta < r.desde;
    insert into gastos_recurrentes (nombre, local, proveedor_id, monto, monto_variable, forma_pago, dia_del_mes, dias_para_vencer, vence_dia, vence_mes_siguiente, desde, hasta, observaciones, cuenta, cuenta_debito_id)
    values (r.nombre, r.local, p.id, r.monto, r.monto_variable, r.forma_pago, r.dia_del_mes, r.dias_para_vencer, r.vence_dia, r.vence_mes_siguiente, r.desde, r.hasta, r.observaciones, r.cuenta,
            pg_temp.caja_prod(r.cuenta_debito));
    insert into config_cambios (que, detalle) values ('Gasto que se repite', r.nombre || ' · ' || r.local || ' · desde ' || to_char(r.desde, 'DD-MM-YYYY'));
  end loop;

  -- 9. Qué cliente de Posberry es cada local (los nuevos ya lo toman solos del nombre, por trigger).
  with x as (select * from jsonb_to_recordset(d->'clientes') x(posberry_id uuid, nombre text, local text))
  update clientes c set local = x.local from x where c.posberry_id = x.posberry_id and c.local is null;
  get diagnostics v_n = row_count;
  if v_n > 0 then insert into config_cambios (que, detalle) values ('Clientes que son un local', v_n::text); end if;

  -- 10. Plan de cuentas y tablero: los dejan las migraciones. Si algo difiere, se avisa y no se toca.
  insert into config_cambios (que, detalle)
  select 'OJO: cuenta del plan distinta en producción', coalesce(q.x->>'codigo', z.codigo) || ' ' || coalesce(q.x->>'nombre', z.nombre)
    from jsonb_array_elements(d->'plan') q(x) full join plan_cuentas z on z.codigo = q.x->>'codigo'
    where q.x is null or z.codigo is null or to_jsonb(z) <> q.x;
  insert into config_cambios (que, detalle)
  select 'OJO: comportamiento del tablero distinto en producción', coalesce(q.x->>'agrupacion', z.agrupacion)
    from jsonb_array_elements(d->'tablero') q(x)
    full join tablero_comportamiento z on z.tablero = q.x->>'tablero' and z.agrupacion = q.x->>'agrupacion'
    where q.x is null or z.tablero is null or to_jsonb(z) <> q.x;
end $config$;
