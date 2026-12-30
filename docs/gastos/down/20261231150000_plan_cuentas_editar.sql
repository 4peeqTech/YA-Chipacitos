-- Reversión de 20261231150000_plan_cuentas_editar.sql. Las cuentas que se agregaron o renombraron quedan: pueden tener gastos.
-- Las apagadas se vuelven a ofrecer (se pierde la marca). El historial de cambios queda guardado.
CREATE OR REPLACE FUNCTION public._gastos_cuenta_valida(p_cuenta text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from plan_cuentas where codigo = p_cuenta and imputable and uso_gastos is not null);
$function$;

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

create or replace view public.v_gastos_todos as
 SELECT g.id,
    g.fecha,
    g.local,
    g.rubro,
    g.categoria,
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
    g.categoria,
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

-- Las copias de cada gasto vuelven a mandar: se ponen al día en los meses abiertos.
update public.gastos g set rubro = p.rubro_gasto, categoria = p.categoria_gasto
  from public.plan_cuentas p
  where p.codigo = g.cuenta and (g.rubro, g.categoria) is distinct from (p.rubro_gasto, p.categoria_gasto)
    and not public._periodo_cerrado(public._gasto_periodo(g.periodo, g.fecha));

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
  left join plan_cuentas pc on pc.codigo = g.cuenta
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
        and g.rubro is not distinct from pc.rubro_gasto and g.categoria is not distinct from pc.categoria_gasto
        and (g.cuenta is not null or not g.cuenta_automatica)
        and not exists (
          select 1 from gastos_vencimientos v
          where v.gasto_id = g.id
            and (v.importe <> g.monto
                 or v.fecha is distinct from case when g.comprobante_tipo = 'NC' then g.fecha else g.fecha_vencimiento end)
            and not exists (select 1 from gastos_vencimientos o where o.gasto_id = g.id and o.id <> v.id))));
$function$;

drop function if exists public.plan_cuentas_deshacer(bigint), public.tablero_comportamiento_guardar(text, text, text), public.plan_cuenta_borrar(text),
  public.plan_cuenta_mover(text, text), public.plan_cuenta_encender(text), public.plan_cuenta_apagar(text, text), public.plan_cuenta_guardar(text, jsonb),
  public.plan_cuenta_uso(text), public._plan_cuenta_grupo(text, int), public._plan_cuenta_uso_gastos(text, boolean), public._plan_cuenta_linea(text, text),
  public._plan_cuenta_nombre(text, text, text), public._plan_cuenta_exigir_sin_uso(plan_cuentas, text), public._plan_cuenta_tomar(text),
  public._plan_cuenta_uso(text), public._plan_cuentas_codigo_nuevo(text), public._plan_cuentas_acomodar();
drop trigger if exists plan_cuentas_historial on public.plan_cuentas;
drop trigger if exists tablero_comportamiento_historial on public.tablero_comportamiento;
drop function if exists public._plan_cuentas_historial();
drop function if exists public.plan_cuentas_cambios(text, int), public._plan_cambio_es_ultimo(bigint, text, text), public._plan_cambio_nombre(bigint, text);
drop function if exists public._plan_cuentas_editar();

grant insert, update, delete, truncate on public.tablero_comportamiento to anon, authenticated;
create policy tablero_comportamiento_cambia on public.tablero_comportamiento for all to authenticated
  using ((select _tesoreria_gestionar())) with check ((select _tesoreria_gestionar()));

delete from public.persona_permisos pp using public.profiles pr
  where pr.id = pp.persona_id and pr.nombre = 'Ricardo Cabrera' and pp.permiso = 'pantalla:plan_cuentas';
delete from public.persona_permisos where permiso = 'plan_cuentas.editar';
delete from public.permisos_catalogo where clave = 'plan_cuentas.editar';
alter table public.plan_cuentas drop column if exists activa, drop column if exists del_sistema;
