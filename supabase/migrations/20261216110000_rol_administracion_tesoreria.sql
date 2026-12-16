-- Rol «Administración y Tesorería» (pedido de Santiago, 16-12): Ceci deja de ser Admin y
-- ve solo Gastos, Tesorería, los parámetros de plata y las facturas de Compras. Rubén (u otro
-- que la cubra) se crea con este rol cuando haga falta.
--
-- Hasta acá, Gastos funcionaba solo para Admin: las tablas, el bucket de comprobantes y las
-- funciones que cargan pedían es_admin(). Ahora piden la pantalla o la acción del catálogo:
--   ver Gastos            → _gastos_ver(): pantalla Gastos, Agenda o Resumen por local, o pagar/cargar
--   cargar y editar       → acción nueva «Cargar y editar gastos» (gastos.cargar)
--   anular un gasto       → «Anular gastos y pagos» (gastos.anular), como ya pasaba con los pagos
--   gastos que se repiten → pantalla «Que se repiten»; clasificar Fudo → pantalla «Clasificar Fudo»
--   unidades y razones    → pantalla «Unidades y razones sociales»; proveedores → pantalla «Proveedores»
--   facturas de Compras   → «Ver la plata de Compras» (las vistas que las listan pedían Admin)
-- Esas cinco pantallas dejan de ser «solo Admin» en el catálogo, para poder darlas.
-- Admin sigue entrando a todo. Las funciones y vistas salen de pg_get_functiondef/pg_get_viewdef
-- de dev (16-12): solo cambia el control. Reversión: docs/gastos/down/.

-- ---------------------------------------------------------------------------- 1. quién puede qué
create or replace function public._gastos_ver() returns boolean
language sql stable security definer set search_path = public as $$
  select es_admin() or tiene_permiso('pantalla:gastos') or tiene_permiso('pantalla:gastos_pendientes')
      or tiene_permiso('pantalla:resumen') or tiene_permiso('gastos.pagar') or tiene_permiso('gastos.cargar');
$$;
create or replace function public._gastos_cargar() returns boolean
language sql stable security definer set search_path = public as $$
  select es_admin() or tiene_permiso('gastos.cargar');
$$;
create or replace function public._gastos_config() returns boolean
language sql stable security definer set search_path = public as $$
  select es_admin() or tiene_permiso('pantalla:gastos_recurrentes');
$$;
create or replace function public._gastos_clasificar() returns boolean
language sql stable security definer set search_path = public as $$
  select es_admin() or tiene_permiso('pantalla:gastos_clasificar');
$$;
create or replace function public._unidades_gestionar() returns boolean
language sql stable security definer set search_path = public as $$
  select es_admin() or tiene_permiso('pantalla:unidades');
$$;
create or replace function public._proveedores_gestionar() returns boolean
language sql stable security definer set search_path = public as $$
  select es_admin() or tiene_permiso('pantalla:proveedores');
$$;
grant execute on function public._gastos_ver(), public._gastos_cargar(), public._gastos_config(), public._gastos_clasificar(),
  public._unidades_gestionar(), public._proveedores_gestionar() to authenticated;

-- ---------------------------------------------------------------------------- 2. catálogo
insert into public.permisos_catalogo (clave, tipo, area, nombre, solo_admin, reservada)
values ('gastos.cargar', 'accion', 'administracion', 'Cargar y editar gastos', false, false)
on conflict (clave) do update set nombre = excluded.nombre, tipo = excluded.tipo, area = excluded.area;
update public.permisos_catalogo set solo_admin = false
where clave in ('pantalla:gastos_recurrentes', 'pantalla:gastos_clasificar', 'pantalla:unidades', 'pantalla:proveedores', 'pantalla:compras-facturas');

-- ---------------------------------------------------------------------------- 3. lectura de tablas

drop policy if exists "gastos_ver_lee" on public.gastos;
create policy "gastos_ver_lee" on public.gastos for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.gastos_pagos;
create policy "gastos_ver_lee" on public.gastos_pagos for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.gastos_adjuntos;
create policy "gastos_ver_lee" on public.gastos_adjuntos for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.gastos_recurrentes;
create policy "gastos_ver_lee" on public.gastos_recurrentes for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.gastos_fudo_equivalencias;
create policy "gastos_ver_lee" on public.gastos_fudo_equivalencias for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.gastos_fudo_sync;
create policy "gastos_ver_lee" on public.gastos_fudo_sync for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.fudo_gastos;
create policy "gastos_ver_lee" on public.fudo_gastos for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.fudo_proveedores;
create policy "gastos_ver_lee" on public.fudo_proveedores for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.fudo_categorias_gasto;
create policy "gastos_ver_lee" on public.fudo_categorias_gasto for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.fudo_metodos_pago;
create policy "gastos_ver_lee" on public.fudo_metodos_pago for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.fudo_pagos;
create policy "gastos_ver_lee" on public.fudo_pagos for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_reparto_lectura" on public.gastos_reparto;
create policy "gastos_reparto_lectura" on public.gastos_reparto for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_vencimientos_lectura" on public.gastos_vencimientos;
create policy "gastos_vencimientos_lectura" on public.gastos_vencimientos for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.cajas;
create policy "gastos_ver_lee" on public.cajas for select to authenticated using ((select _gastos_ver()));
drop policy if exists "gastos_ver_lee" on public.formas_pago;
create policy "gastos_ver_lee" on public.formas_pago for select to authenticated using ((select _gastos_ver()) or (select _tesoreria_ver()));
drop policy if exists "formas_pago_gestion" on public.formas_pago;
create policy "formas_pago_gestion" on public.formas_pago for all to authenticated
  using ((select tiene_permiso('pantalla:formas_pago'))) with check ((select tiene_permiso('pantalla:formas_pago')));
drop policy if exists "gastos_ver_lee" on public.proveedores;
create policy "gastos_ver_lee" on public.proveedores for select to authenticated
  using ((select _gastos_ver()) or (select _tesoreria_ver()) or (select _proveedores_gestionar()));
drop policy if exists "plata_ve_locales_config" on public.locales_config;
create policy "plata_ve_locales_config" on public.locales_config for select to authenticated
  using ((select _gastos_ver()) or (select _tesoreria_ver()) or (select _unidades_gestionar()));
drop policy if exists "unidades_cambian_locales_config" on public.locales_config;
create policy "unidades_cambian_locales_config" on public.locales_config for update to authenticated
  using ((select _unidades_gestionar())) with check ((select _unidades_gestionar()));
drop policy if exists "razones_sociales_gestion" on public.razones_sociales;
create policy "razones_sociales_gestion" on public.razones_sociales for all to authenticated
  using ((select _unidades_gestionar())) with check ((select _unidades_gestionar()));

-- Comprobantes (bucket privado): los ven y suben quienes trabajan con Gastos, Tesorería o las facturas de Compras.
drop policy if exists "plata lee comprobantes" on storage.objects;
create policy "plata lee comprobantes" on storage.objects for select to authenticated
  using (bucket_id = 'comprobantes' and ((select public._gastos_ver()) or (select public._tesoreria_ver()) or (select public.tiene_permiso('compras.ver_plata'))));
drop policy if exists "plata sube comprobantes" on storage.objects;
create policy "plata sube comprobantes" on storage.objects for insert to authenticated
  with check (bucket_id = 'comprobantes' and ((select public._gastos_cargar()) or (select public.tiene_permiso('gastos.pagar'))
                                              or (select public._tesoreria_gestionar()) or (select public.tiene_permiso('compras.facturas'))));
drop policy if exists "plata borra comprobantes" on storage.objects;
create policy "plata borra comprobantes" on storage.objects for delete to authenticated
  using (bucket_id = 'comprobantes' and ((select public._gastos_cargar()) or (select public.tiene_permiso('compras.facturas'))));


-- ---------------------------------------------------------------------------- 4. vistas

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
        CASE
            WHEN g.comprobante_tipo = 'NC'::text THEN '-1'::integer
            ELSE 1
        END::numeric * COALESCE(pg.pagado, 0::numeric) AS pagado,
    GREATEST(g.monto -
        CASE
            WHEN g.comprobante_tipo = 'NC'::text THEN '-1'::integer
            ELSE 1
        END::numeric * COALESCE(pg.pagado, 0::numeric), 0::numeric) AS saldo,
    COALESCE(pg.pagos, 0::bigint) AS pagos,
    COALESCE(adj.adjuntos, 0::bigint) AS adjuntos,
    (g.estado = ANY (ARRAY['Pendiente de pago'::text, 'Parcial'::text])) AND g.fecha_vencimiento < CURRENT_DATE AND g.comprobante_tipo IS DISTINCT FROM 'NC'::text AS vencido,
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
            WHEN g.comprobante_tipo = 'NC'::text THEN '-1'::integer
            ELSE 1
        END AS signo,
    COALESCE(co.costo, 0::numeric) AS costo,
    COALESCE(rep.reparto, '[]'::jsonb) AS reparto,
    COALESCE(ven.vencimientos, '[]'::jsonb) AS vencimientos,
    g.fudo_espera
   FROM gastos g
     LEFT JOIN plan_cuentas cu ON cu.codigo = g.cuenta
     LEFT JOIN proveedores pr ON pr.id = g.proveedor_id
     LEFT JOIN profiles pc ON pc.id = g.created_by
     LEFT JOIN profiles pa ON pa.id = g.anulado_por
     LEFT JOIN compras_facturas f ON f.gasto_id = g.id
     LEFT JOIN compras_pedidos ped ON ped.id = f.pedido_id
     LEFT JOIN LATERAL ( SELECT sum(a.monto) AS pagado,
            count(*) AS pagos
           FROM gastos_pagos a
             JOIN pagos p ON p.id = a.pago_id
          WHERE a.gasto_id = g.id AND p.anulado_en IS NULL) pg ON true
     LEFT JOIN LATERAL ( SELECT p.fecha,
            c.nombre AS caja,
            p.comprobante_url,
            p.forma_pago,
            p.registrado_por
           FROM gastos_pagos a
             JOIN pagos p ON p.id = a.pago_id
             LEFT JOIN cajas c ON c.id = p.cuenta_id
          WHERE a.gasto_id = g.id AND p.anulado_en IS NULL
          ORDER BY p.fecha DESC, p.created_at DESC
         LIMIT 1) up ON true
     LEFT JOIN profiles pp ON pp.id = up.registrado_por
     LEFT JOIN LATERAL ( SELECT count(*) AS adjuntos
           FROM gastos_adjuntos a
          WHERE a.gasto_id = g.id) adj ON true
     LEFT JOIN LATERAL ( SELECT sum(c.costo) AS costo
           FROM v_gastos_costo_unidad c
          WHERE c.gasto_id = g.id) co ON true
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) ORDER BY r.unidad) AS reparto
           FROM gastos_reparto r
          WHERE r.gasto_id = g.id) rep ON true
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) ORDER BY v.nro) AS vencimientos
           FROM gastos_vencimientos v
          WHERE v.gasto_id = g.id) ven ON true
  WHERE _gastos_ver();

create or replace view public.v_gastos_recurrentes as
 SELECT r.id,
    r.nombre,
    r.local,
    r.proveedor_id,
    r.monto,
    r.monto_variable,
    r.forma_pago,
    r.dia_del_mes,
    r.dias_para_vencer,
    r.desde,
    r.hasta,
    r.activo,
    r.observaciones,
    r.creado_por,
    r.created_at,
    r.updated_at,
    r.cuenta,
    pr.nombre AS proveedor_nombre,
    u.periodo AS ultimo_periodo,
    u.monto AS ultimo_monto,
    COALESCE(c.generados, 0::bigint) AS generados,
        CASE
            WHEN r.activo THEN ( SELECT x.f
               FROM ( SELECT _gastos_dia_del_periodo(m.m::date, r.dia_del_mes::integer) AS f
                       FROM generate_series(date_trunc('month'::text, GREATEST(r.desde, (now() AT TIME ZONE 'America/Argentina/Buenos_Aires'::text)::date)::timestamp with time zone), date_trunc('month'::text, GREATEST(r.desde, (now() AT TIME ZONE 'America/Argentina/Buenos_Aires'::text)::date)::timestamp with time zone) + '1 mon'::interval, '1 mon'::interval) m(m)) x
              WHERE x.f >= GREATEST(r.desde, (now() AT TIME ZONE 'America/Argentina/Buenos_Aires'::text)::date) AND NOT (EXISTS ( SELECT 1
                       FROM gastos g
                      WHERE g.recurrente_id = r.id AND g.periodo = to_char(x.f::timestamp with time zone, 'YYYY-MM'::text))) AND (r.hasta IS NULL OR x.f <= r.hasta)
              ORDER BY x.f
             LIMIT 1)
            ELSE NULL::date
        END AS proximo,
    cu.nombre AS cuenta_nombre
   FROM gastos_recurrentes r
     LEFT JOIN plan_cuentas cu ON cu.codigo = r.cuenta
     LEFT JOIN proveedores pr ON pr.id = r.proveedor_id
     LEFT JOIN LATERAL ( SELECT g.periodo,
            g.monto
           FROM gastos g
          WHERE g.recurrente_id = r.id
          ORDER BY g.periodo DESC
         LIMIT 1) u ON true
     LEFT JOIN LATERAL ( SELECT count(*) AS generados
           FROM gastos g
          WHERE g.recurrente_id = r.id) c ON true
  WHERE _gastos_ver();

create or replace view public.v_gastos_pagos as
 SELECT p.id,
    a.gasto_id,
    p.fecha,
    a.monto,
    p.forma_pago,
    c.nombre AS caja,
    p.comprobante_url,
    p.origen,
    p.fudo_payment_id,
    p.registrado_por,
    p.created_at,
    p.anulado_en,
    p.anulado_por,
    p.anulado_motivo,
    rp.nombre AS registrado_por_nombre,
    ap.nombre AS anulado_por_nombre,
    p.importe AS pago_importe,
    ( SELECT count(DISTINCT x.gasto_id) AS count
           FROM gastos_pagos x
          WHERE x.pago_id = p.id) AS pago_gastos,
    p.cuenta_id,
    p.nota,
    a.id AS aplicacion_id,
    a.cheque_id,
    ch.numero AS cheque_numero,
    ch.rechazo_fecha AS cheque_rechazo_fecha,
    ch.rechazo_motivo AS cheque_rechazo_motivo,
    ( SELECT string_agg((_cheque_tipo_texto(x.tipo) || ' N° '::text) || x.numero, ', '::text ORDER BY x.numero) AS string_agg
           FROM cheques x
          WHERE x.pago_id = p.id) AS pago_cheques,
    ( SELECT jsonb_agg(jsonb_build_object('nro', q.nro, 'mes', q.mes, 'importe', q.importe, 'pagada', q.movimiento_id IS NOT NULL, 'pagada_el', mv.fecha) ORDER BY q.nro) AS jsonb_agg
           FROM tarjeta_cuotas q
             LEFT JOIN movimientos_cuentas mv ON mv.id = q.movimiento_id
          WHERE q.pago_id = p.id) AS pago_cuotas
   FROM gastos_pagos a
     JOIN pagos p ON p.id = a.pago_id
     LEFT JOIN cajas c ON c.id = p.cuenta_id
     LEFT JOIN profiles rp ON rp.id = p.registrado_por
     LEFT JOIN profiles ap ON ap.id = p.anulado_por
     LEFT JOIN cheques ch ON ch.id = a.cheque_id
  WHERE _gastos_ver() OR tiene_permiso('gastos.pagar'::text);

create or replace view public.v_compras_facturas as
 SELECT f.id,
    f.pedido_id,
    f.proveedor_id,
    f.tipo_comprobante,
    f.numero,
    f.numero_normalizado,
    f.fecha,
    f.fecha_vencimiento,
    f.subtotal,
    f.iva,
    f.total,
    f.total_papel,
    f.mercaderia_llego,
    f.estado,
    f.observaciones,
    f.created_at,
    f.confirmada_en,
    f.anulada_en,
    f.anulada_motivo,
    ped.numero AS pedido_numero,
    pr.nombre AS proveedor_nombre,
    pc.nombre AS creado_por_nombre,
    pcf.nombre AS confirmada_por_nombre,
    pa.nombre AS anulada_por_nombre,
    COALESCE(f.gasto_id, fo.gasto_id) AS gasto_id,
    f.gasto_generado,
    COALESCE(g.estado, go.estado) AS gasto_estado,
    COALESCE(g.local, go.local) AS gasto_local,
    ped.estado_recepcion AS pedido_estado_recepcion,
    (( SELECT count(*) AS count
           FROM compras_factura_discrepancias d
          WHERE d.factura_id = f.id AND d.resolucion = 'pendiente'::text))::integer AS diferencias_pendientes,
    f.factura_origen_id,
    fo.numero AS factura_origen_numero,
    f.nc_gasto,
    f.gasto_descontado,
    COALESCE(g.monto, go.monto) AS gasto_monto,
    dv.id AS devolucion_id,
        CASE
            WHEN dv.id IS NOT NULL THEN _compras_codigo_devolucion(ped.numero, dv.secuencia)
            ELSE NULL::text
        END AS devolucion_codigo,
    COALESCE(( SELECT sum(nc.total) AS sum
           FROM compras_facturas nc
          WHERE nc.factura_origen_id = f.id AND nc.tipo_comprobante = 'nota_credito'::text AND nc.estado = 'confirmada'::text), 0::numeric) AS notas_credito_total
   FROM compras_facturas f
     JOIN compras_pedidos ped ON ped.id = f.pedido_id
     LEFT JOIN proveedores pr ON pr.id = f.proveedor_id
     LEFT JOIN profiles pc ON pc.id = f.creado_por
     LEFT JOIN profiles pcf ON pcf.id = f.confirmada_por
     LEFT JOIN profiles pa ON pa.id = f.anulada_por
     LEFT JOIN gastos g ON g.id = f.gasto_id
     LEFT JOIN compras_facturas fo ON fo.id = f.factura_origen_id
     LEFT JOIN gastos go ON go.id = fo.gasto_id
     LEFT JOIN compras_devoluciones dv ON f.tipo_comprobante = 'nota_credito'::text AND dv.pedido_id = f.pedido_id AND dv.secuencia = NULLIF("substring"(f.observaciones, 'D-[0-9]+-([0-9]+)'::text), ''::text)::integer
  WHERE (es_admin() OR tiene_permiso('compras.ver_plata'::text));

create or replace view public.v_compras_factura_diferencias as
 SELECT d.id,
    d.factura_id,
    f.pedido_id,
    d.clave,
    d.pedido_item_id,
    d.item_id,
    d.descripcion,
    d.unidad,
    d.cantidad_recibida,
    d.cantidad_facturada,
    d.diferencia,
    d.resolucion,
    d.movimiento_id,
    d.nota,
    d.resuelto_en,
    pr.nombre AS resuelto_por_nombre,
    i.unidad_base,
    i.cantidad_por_unidad AS contenido,
    re.base AS recibida_base,
    COALESCE(re.base_real, false) AS recibida_base_real,
    fa.base AS facturada_base,
    COALESCE(fa.base_real, false) AS facturada_base_real,
    COALESCE(dvl.cantidad, 0::numeric) AS devuelta,
    COALESCE(acl.cantidad, 0::numeric) AS acreditada,
    d.devolucion_id,
        CASE
            WHEN dv.id IS NOT NULL THEN _compras_codigo_devolucion(pd.numero, dv.secuencia)
            ELSE NULL::text
        END AS devolucion_codigo
   FROM compras_factura_discrepancias d
     JOIN compras_facturas f ON f.id = d.factura_id
     LEFT JOIN profiles pr ON pr.id = d.resuelto_por
     LEFT JOIN compras_items i ON i.id = d.item_id
     LEFT JOIN compras_devoluciones dv ON dv.id = d.devolucion_id
     LEFT JOIN compras_pedidos pd ON pd.id = dv.pedido_id
     LEFT JOIN LATERAL ( SELECT sum(x.signo::numeric * COALESCE(x.cantidad_base, x.cantidad * i.cantidad_por_unidad)) AS base,
            bool_and(x.cantidad_base IS NOT NULL) FILTER (WHERE x.signo = 1) AND COALESCE(bool_and(x.cantidad_base IS NOT NULL) FILTER (WHERE x.signo = '-1'::integer), true) AS base_real
           FROM ( SELECT 1 AS signo,
                    fi.cantidad,
                    fi.cantidad_base
                   FROM compras_factura_items fi
                  WHERE fi.factura_id = d.factura_id AND fi.item_id = d.item_id
                UNION ALL
                 SELECT '-1'::integer,
                    fi.cantidad,
                    fi.cantidad_base
                   FROM compras_facturas nc
                     JOIN compras_factura_items fi ON fi.factura_id = nc.id
                  WHERE nc.factura_origen_id = d.factura_id AND nc.tipo_comprobante = 'nota_credito'::text AND nc.estado = 'confirmada'::text AND fi.item_id = d.item_id) x
         HAVING count(*) FILTER (WHERE x.signo = 1) > 0) fa ON true
     LEFT JOIN LATERAL ( SELECT sum(x.signo::numeric * COALESCE(x.cantidad_base, x.cantidad * i.cantidad_por_unidad)) AS base,
            bool_and(x.cantidad_base IS NOT NULL) FILTER (WHERE x.signo = 1) AND COALESCE(bool_and(x.cantidad_base IS NOT NULL) FILTER (WHERE x.signo = '-1'::integer), true) AS base_real
           FROM ( SELECT 1 AS signo,
                    ri.cantidad,
                    ri.cantidad_base
                   FROM compras_remito_items ri
                     JOIN compras_remitos r ON r.id = ri.remito_id
                  WHERE r.pedido_id = f.pedido_id AND ri.item_id = d.item_id
                UNION ALL
                 SELECT '-1'::integer,
                    di.cantidad,
                    di.cantidad_base
                   FROM compras_devoluciones dd
                     JOIN compras_devolucion_items di ON di.devolucion_id = dd.id
                  WHERE dd.pedido_id = f.pedido_id AND dd.estado = 'activa'::text AND dd.devuelve_mercaderia AND di.item_id = d.item_id) x
         HAVING count(*) FILTER (WHERE x.signo = 1) > 0) re ON true
     LEFT JOIN LATERAL ( SELECT sum(di.cantidad) AS cantidad
           FROM compras_devoluciones dd
             JOIN compras_devolucion_items di ON di.devolucion_id = dd.id
          WHERE dd.pedido_id = f.pedido_id AND dd.estado = 'activa'::text AND dd.devuelve_mercaderia AND di.item_id = d.item_id) dvl ON true
     LEFT JOIN LATERAL ( SELECT sum(fi.cantidad) AS cantidad
           FROM compras_facturas nc
             JOIN compras_factura_items fi ON fi.factura_id = nc.id
          WHERE nc.factura_origen_id = d.factura_id AND nc.tipo_comprobante = 'nota_credito'::text AND nc.estado = 'confirmada'::text AND fi.item_id = d.item_id) acl ON true
  WHERE (es_admin() OR tiene_permiso('compras.ver_plata'::text));

create or replace view public.v_compras_insumo_documentos as
 SELECT 'remito'::text AS tipo,
    ri.id AS linea_id,
    ri.item_id,
    r.id AS documento_id,
    r.fecha,
    (('R-'::text || lpad(p.numero::text, 4, '0'::text)) || '-'::text) || lpad(r.secuencia::text, 2, '0'::text) AS codigo,
    r.origen,
    NULL::text AS tipo_comprobante,
    p.id AS pedido_id,
    p.numero AS pedido_numero,
    p.proveedor_id,
    pr.nombre AS proveedor_nombre,
    ri.cantidad,
    ri.cantidad_base,
    NULL::text AS precio_por,
    NULL::numeric AS precio_unitario,
    NULL::numeric AS subtotal,
    r.created_at AS cargado_en
   FROM compras_remito_items ri
     JOIN compras_remitos r ON r.id = ri.remito_id
     JOIN compras_pedidos p ON p.id = r.pedido_id
     LEFT JOIN proveedores pr ON pr.id = p.proveedor_id
  WHERE ri.item_id IS NOT NULL AND tiene_acceso_compras()
UNION ALL
 SELECT 'factura'::text AS tipo,
    fi.id AS linea_id,
    fi.item_id,
    f.id AS documento_id,
    f.fecha,
    f.numero AS codigo,
    NULL::text AS origen,
    f.tipo_comprobante,
    f.pedido_id,
    p.numero AS pedido_numero,
    f.proveedor_id,
    pr.nombre AS proveedor_nombre,
    fi.cantidad,
    fi.cantidad_base,
    fi.precio_por,
    fi.precio_unitario,
    fi.subtotal,
    f.confirmada_en AS cargado_en
   FROM compras_factura_items fi
     JOIN compras_facturas f ON f.id = fi.factura_id AND f.estado = 'confirmada'::text
     LEFT JOIN compras_pedidos p ON p.id = f.pedido_id
     LEFT JOIN proveedores pr ON pr.id = f.proveedor_id
  WHERE fi.item_id IS NOT NULL AND (es_admin() OR tiene_permiso('compras.ver_plata'::text));

create or replace view public.v_compras_pedido_eventos as
 SELECT id,
    pedido_id,
    tipo,
    fecha,
    persona_id,
    persona,
    detalle
   FROM ( SELECT e.id,
            e.pedido_id,
            e.tipo,
            e.creado_en AS fecha,
            e.creado_por AS persona_id,
            pr.nombre AS persona,
            e.detalle
           FROM compras_pedido_eventos e
             LEFT JOIN profiles pr ON pr.id = e.creado_por
        UNION ALL
         SELECT r.id,
            r.pedido_id,
            'remito_creado'::text,
            r.created_at,
            r.creado_por,
            pr.nombre,
            jsonb_build_object('remito_id', r.id, 'secuencia', r.secuencia, 'fecha', r.fecha) AS jsonb_build_object
           FROM compras_remitos r
             LEFT JOIN profiles pr ON pr.id = r.creado_por
          WHERE NOT (EXISTS ( SELECT 1
                   FROM compras_pedido_eventos e
                  WHERE e.tipo = 'remito_creado'::text AND (e.detalle ->> 'remito_id'::text) = r.id::text))
        UNION ALL
         SELECT f.id,
            f.pedido_id,
            'factura'::text,
            f.confirmada_en,
            f.confirmada_por,
            pr.nombre,
            jsonb_build_object('factura_id', f.id, 'numero', f.numero) AS jsonb_build_object
           FROM compras_facturas f
             LEFT JOIN profiles pr ON pr.id = f.confirmada_por
          WHERE f.confirmada_en IS NOT NULL AND f.tipo_comprobante = 'factura'::text AND (es_admin() OR tiene_permiso('compras.ver_plata'::text))
        UNION ALL
         SELECT f.id,
            f.pedido_id,
            'factura_anulada'::text,
            f.anulada_en,
            f.anulada_por,
            pr.nombre,
            jsonb_build_object('factura_id', f.id, 'numero', f.numero) AS jsonb_build_object
           FROM compras_facturas f
             LEFT JOIN profiles pr ON pr.id = f.anulada_por
          WHERE f.anulada_en IS NOT NULL AND f.tipo_comprobante = 'factura'::text AND (es_admin() OR tiene_permiso('compras.ver_plata'::text))
        UNION ALL
         SELECT d.id,
            f.pedido_id,
            'diferencia'::text,
            d.resuelto_en,
            d.resuelto_por,
            pr.nombre,
            jsonb_build_object('resolucion', d.resolucion, 'insumo', d.descripcion, 'item_id', d.item_id, 'factura_id', f.id) AS jsonb_build_object
           FROM compras_factura_discrepancias d
             JOIN compras_facturas f ON f.id = d.factura_id
             LEFT JOIN profiles pr ON pr.id = d.resuelto_por
          WHERE d.resuelto_en IS NOT NULL AND (es_admin() OR tiene_permiso('compras.ver_plata'::text))
        UNION ALL
         SELECT f.id,
            f.pedido_id,
            'nota_credito'::text,
            f.confirmada_en,
            f.confirmada_por,
            pr.nombre,
            jsonb_build_object('factura_id', f.id, 'numero', f.numero, 'total', f.total, 'factura_origen_id', f.factura_origen_id, 'devolucion_id', dv.id, 'secuencia', dv.secuencia, 'gasto', f.nc_gasto) AS jsonb_build_object
           FROM compras_facturas f
             LEFT JOIN profiles pr ON pr.id = f.confirmada_por
             LEFT JOIN compras_devoluciones dv ON dv.pedido_id = f.pedido_id AND dv.secuencia = NULLIF("substring"(f.observaciones, 'D-[0-9]+-([0-9]+)'::text), ''::text)::integer
          WHERE f.tipo_comprobante = 'nota_credito'::text AND f.confirmada_en IS NOT NULL AND (es_admin() OR tiene_permiso('compras.ver_plata'::text))
        UNION ALL
         SELECT f.id,
            f.pedido_id,
            'nota_credito_anulada'::text,
            f.anulada_en,
            f.anulada_por,
            pr.nombre,
            jsonb_build_object('factura_id', f.id, 'numero', f.numero, 'total', f.total, 'factura_origen_id', f.factura_origen_id, 'motivo', f.anulada_motivo, 'devolucion_id', dv.id, 'secuencia', dv.secuencia) AS jsonb_build_object
           FROM compras_facturas f
             LEFT JOIN profiles pr ON pr.id = f.anulada_por
             LEFT JOIN compras_devoluciones dv ON dv.pedido_id = f.pedido_id AND dv.secuencia = NULLIF("substring"(f.observaciones, 'D-[0-9]+-([0-9]+)'::text), ''::text)::integer
          WHERE f.tipo_comprobante = 'nota_credito'::text AND f.anulada_en IS NOT NULL AND (es_admin() OR tiene_permiso('compras.ver_plata'::text))) v
  WHERE tiene_acceso_compras();


-- ---------------------------------------------------------------------------- 5. funciones que guardan

CREATE OR REPLACE FUNCTION public.gastos_guardar(p_id uuid DEFAULT NULL::uuid, p_fecha date DEFAULT NULL::date, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_forma_pago text DEFAULT NULL::text, p_observaciones text DEFAULT NULL::text, p_pago jsonb DEFAULT NULL::jsonb, p_fecha_vencimiento date DEFAULT NULL::date, p_comprobante jsonb DEFAULT NULL::jsonb, p_sin_proveedor_motivo text DEFAULT NULL::text, p_periodo text DEFAULT NULL::text, p_reparto jsonb DEFAULT NULL::jsonb, p_vencimientos jsonb DEFAULT NULL::jsonb, p_motivo text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pago_cta   uuid;
  v_pago_ftipo text;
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
  if not _gastos_cargar() then
    raise exception 'No tenés permiso para cargar gastos.';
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
      -- G5: el pago es un documento con su aplicación. La cuenta viene por id o por el nombre de la caja,
      -- y tiene que existir y coincidir con la forma (las mismas reglas que pagos_registrar).
      if v_tipo = 'NC' then
        raise exception 'Una nota de crédito no se paga: es plata a favor con el proveedor y se descuenta al pagarle una factura.';
      end if;
      v_pago_cta := coalesce(nullif(p_pago->>'cuenta_id', '')::uuid, _cuenta_por_nombre(p_pago->>'caja'));
      if v_pago_cta is null then
        raise exception 'No encontramos la cuenta «%». Recargá la página y elegila de nuevo.', coalesce(p_pago->>'caja', '');
      end if;
      select tipo into v_pago_ftipo from formas_pago where nombre = btrim(p_forma_pago);
      if v_pago_ftipo in ('cta_cte', 'cheque_terceros', 'saldo_a_favor') then
        raise exception 'Con «%» no se carga como pagado: cargalo pendiente y pagalo desde la Agenda de pagos.', btrim(p_forma_pago);
      end if;
      if not _forma_cuenta_valida(v_pago_ftipo, (select tipo from cajas where id = v_pago_cta)) then
        raise exception 'Con % la plata sale de una cuenta de tipo %: % es de tipo %.', btrim(p_forma_pago),
          _forma_cuenta_texto(v_pago_ftipo), (select nombre from cajas where id = v_pago_cta), (select tipo from cajas where id = v_pago_cta);
      end if;
      perform _pago_crear((p_pago->>'fecha_pago')::date, p_proveedor_id, btrim(p_forma_pago),
              v_pago_cta, v_monto,
              nullif(btrim(p_pago->>'comprobante_url'), ''), 'app', null, v_id, v_monto);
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

  v_pagado := _gasto_pagado(v_gasto.id);
  if v_pagado > 0 and p_proveedor_id is distinct from v_gasto.proveedor_id then
    raise exception 'Este gasto ya tiene pagos: el proveedor no se cambia. Si está mal, anulá los pagos primero.';
  end if;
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
$function$;

CREATE OR REPLACE FUNCTION public.gastos_agregar_adjunto(p_gasto_id uuid DEFAULT NULL::uuid, p_ruta text DEFAULT NULL::text, p_nombre text DEFAULT NULL::text, p_tipo text DEFAULT NULL::text, p_tamano bigint DEFAULT NULL::bigint)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
begin
  if not _gastos_cargar() then
    raise exception 'No tenés permiso para adjuntar archivos.';
  end if;
  if not exists (select 1 from gastos where id = p_gasto_id) then
    raise exception 'No encontramos el gasto. Recargá la página.';
  end if;
  if nullif(btrim(p_ruta), '') is null or nullif(btrim(p_nombre), '') is null then
    raise exception 'No se pudo registrar el archivo. Probá subirlo de nuevo.';
  end if;
  insert into gastos_adjuntos (gasto_id, ruta, nombre, tipo, tamano, subido_por)
  values (p_gasto_id, btrim(p_ruta), btrim(p_nombre), nullif(btrim(p_tipo), ''), p_tamano, auth.uid())
  returning id into v_id;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_quitar_adjunto(p_id uuid DEFAULT NULL::uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ruta text;
begin
  if not _gastos_cargar() then
    raise exception 'No tenés permiso para quitar archivos.';
  end if;
  delete from gastos_adjuntos where id = p_id returning ruta into v_ruta;
  return v_ruta;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_espera_resolver(p_id uuid, p_periodo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_g     gastos%rowtype;
  v_per   text := nullif(btrim(coalesce(p_periodo, '')), '');
  v_item  jsonb;
  v_caja  text;
  v_res   jsonb;
begin
  if not _gastos_cargar() then
    raise exception 'No tenés permiso para cargar gastos.';
  end if;
  if v_per is null or v_per !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'Elegí el mes al que va el gasto.';
  end if;
  select * into v_g from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Recargá la página.';
  end if;
  if not v_g.en_espera or v_g.estado = 'Anulado' then
    raise exception 'Este gasto ya no está en espera. Recargá la página.';
  end if;
  if v_per < to_char(v_g.fecha, 'YYYY-MM') then
    raise exception 'Un gasto en espera va a su mes (%) o a uno posterior.', to_char(v_g.fecha, 'YYYY-MM');
  end if;
  perform _periodo_abierto(v_per);
  if v_per > to_char(_hoy_ar(), 'YYYY-MM') then
    raise exception 'Elegí un mes que ya empezó.';
  end if;

  v_item := v_g.fudo_espera;
  perform _motivo('Gasto de Fudo en espera: va a ' || v_per || '.');
  update gastos
    set periodo = v_per,
        fecha = case when to_char(fecha, 'YYYY-MM') = v_per then fecha else (v_per || '-01')::date end,
        observaciones = case when to_char(fecha, 'YYYY-MM') = v_per then observaciones
                             else concat_ws(E'\n', nullif(btrim(observaciones), ''),
                                            'Fecha en Fudo: ' || to_char(fecha, 'DD/MM/YYYY') || ' (ese mes estaba cerrado).') end,
        en_espera = false,
        fudo_espera = null
    where id = p_id
    returning * into v_g;

  select caja_default into v_caja from locales_config where sucursal = v_g.local;
  v_res := _gastos_fudo_pagos(p_id, coalesce(v_item, '{}'::jsonb), _cuenta_por_nombre(v_caja));
  if (v_res->>'pendiente')::boolean then
    update gastos set fudo_espera = v_item where id = p_id;
  end if;
  perform gastos_recalcular_estado(p_id);
  perform _motivo(null);
  return v_res || jsonb_build_object('periodo', v_per);
end $function$;

CREATE OR REPLACE FUNCTION public.gastos_anular(p_id uuid DEFAULT NULL::uuid, p_motivo text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gasto   gastos%rowtype;
  v_factura compras_facturas%rowtype;
begin
  if not (es_admin() or tiene_permiso('gastos.anular')) then
    raise exception 'No tenés permiso para anular gastos.';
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
  if exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_gasto.id and p.anulado_en is null) then
    raise exception 'Este gasto tiene pagos registrados: anulalos antes de anular el gasto.';
  end if;
  perform _motivo(p_motivo);
  update gastos
    set estado = 'Anulado', anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo), a_confirmar = false
    where id = v_gasto.id;
  perform _motivo(null);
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
      raise exception 'La cuenta % no se usa en Gastos. Elegí otra.', v_cuenta;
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

CREATE OR REPLACE FUNCTION public.gastos_recurrente_guardar(p_id uuid DEFAULT NULL::uuid, p_nombre text DEFAULT NULL::text, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_monto_variable boolean DEFAULT false, p_forma_pago text DEFAULT NULL::text, p_dia_del_mes integer DEFAULT NULL::integer, p_dias_para_vencer integer DEFAULT NULL::integer, p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_observaciones text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id     uuid;
  v_cuenta text := nullif(btrim(p_cuenta), '');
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
$function$;

CREATE OR REPLACE FUNCTION public.gastos_recurrente_activar(p_id uuid DEFAULT NULL::uuid, p_activo boolean DEFAULT true)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not _gastos_config() then
    raise exception 'No tenés permiso para pausar gastos que se repiten.';
  end if;
  update gastos_recurrentes set activo = coalesce(p_activo, true), updated_at = now() where id = p_id;
  if not found then
    raise exception 'No encontramos ese gasto que se repite. Recargá la página.';
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_recurrente_eliminar(p_id uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not _gastos_config() then
    raise exception 'No tenés permiso para eliminar gastos que se repiten.';
  end if;
  if exists (select 1 from gastos where recurrente_id = p_id) then
    raise exception 'Ya generó gastos: no se elimina, pausalo. Los gastos generados quedan como están.';
  end if;
  delete from gastos_recurrentes where id = p_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_recurrente_cuenta_debito(p_id uuid, p_cuenta_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not (_gastos_config() or _puede_pagar()) then
    raise exception 'No tenés permiso para cambiar los gastos que se repiten.';
  end if;
  if p_cuenta_id is not null and not exists (select 1 from cajas where id = p_cuenta_id and tipo in ('banco', 'mercado_pago', 'otra')) then
    raise exception 'El débito automático sale de un banco, Mercado Pago u otra cuenta.';
  end if;
  update gastos_recurrentes set cuenta_debito_id = p_cuenta_id, updated_at = now() where id = p_id;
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
$function$;

CREATE OR REPLACE FUNCTION public.proveedores_impacto(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_estado text;
  v_ref    jsonb;
begin
  if not _proveedores_gestionar() then
    raise exception 'No autorizado';
  end if;

  select estado into v_estado from proveedores where id = p_id;
  if not found then
    raise exception 'No encontramos el proveedor. Recargá la página.';
  end if;

  v_ref := _proveedores_referencias(p_id);

  return jsonb_build_object(
    'estado', v_estado,
    'abiertos', coalesce((
      select jsonb_agg(jsonb_build_object('id', a.id, 'numero', a.numero) order by a.numero)
      from _compras_pedidos_abiertos_de(p_id) a), '[]'::jsonb),
    'principal_de', coalesce((
      select jsonb_agg(jsonb_build_object('id', i.id, 'nombre', i.nombre) order by i.nombre)
      from compras_item_proveedores ip
      join compras_items i on i.id = ip.item_id
      where ip.proveedor_id = p_id and ip.activo and ip.es_principal and i.estado = 'activo'), '[]'::jsonb),
    'pedido_base', (select count(*) from compras_plantilla_base where proveedor_id = p_id),
    'solicitudes_abiertas', (
      select count(distinct s.id)
      from compras_solicitudes s
      join compras_solicitud_items si on si.solicitud_id = s.id
      where s.estado = 'abierta' and si.incluir and si.proveedor_id = p_id),
    'referencias', v_ref,
    'puede_eliminar', not exists (select 1 from jsonb_each(v_ref) e where (e.value)::int > 0)
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.proveedores_archivar(p_id uuid, p_archivar boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_prov    proveedores%rowtype;
  v_destino text := case when p_archivar then 'archivado' else 'activo' end;
  v_cant    int;
  v_codigos text;
begin
  if not _proveedores_gestionar() then
    raise exception 'No autorizado';
  end if;

  select * into v_prov from proveedores where id = p_id for no key update;
  if not found then
    raise exception 'No encontramos el proveedor. Recargá la página.';
  end if;

  if v_prov.estado = v_destino then
    return jsonb_build_object('cambio', false, 'estado', v_destino);   -- doble clic
  end if;

  if p_archivar then
    select count(*),
           string_agg('P-' || lpad(a.numero::text, 4, '0'), ', ' order by a.numero) filter (where a.rn <= 5)
      into v_cant, v_codigos
    from (select x.numero, row_number() over (order by x.numero) rn from _compras_pedidos_abiertos_de(p_id) x) a;
    if v_cant > 0 then
      raise exception '% tiene % %: %. Recibilos, facturalos o cerralos a mano antes de archivarlo.',
        v_prov.nombre, v_cant,
        case when v_cant = 1 then 'pedido abierto' else 'pedidos abiertos' end,
        v_codigos || case when v_cant > 5 then ' y ' || (v_cant - 5) || ' más' else '' end;
    end if;
  end if;

  update proveedores set estado = v_destino, updated_at = now() where id = p_id;

  return jsonb_build_object('cambio', true, 'estado', v_destino);
end;
$function$;

CREATE OR REPLACE FUNCTION public.proveedores_eliminar(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_nombre text;
  v_ref    jsonb;
  v_partes text[] := '{}';
  v_n      int;
  r        record;
begin
  if not _proveedores_gestionar() then
    raise exception 'No autorizado';
  end if;

  select nombre into v_nombre from proveedores where id = p_id for update;
  if not found then
    raise exception 'No encontramos el proveedor. Recargá la página.';
  end if;

  v_ref := _proveedores_referencias(p_id);
  for r in select * from (values
      ('pedidos', 'pedido', 'pedidos', 1),
      ('pedidos_eliminados', 'pedido eliminado', 'pedidos eliminados', 2),
      ('facturas', 'factura', 'facturas', 3),
      ('gastos', 'gasto', 'gastos', 4),
      ('insumos', 'insumo asociado', 'insumos asociados', 5),
      ('solicitudes', 'solicitud', 'solicitudes', 6),
      ('pedido_base', 'línea del pedido base', 'líneas del pedido base', 7),
      ('historial', 'cambio en el historial de insumos', 'cambios en el historial de insumos', 8)
    ) t(clave, singular, plural, orden) order by orden
  loop
    v_n := (v_ref->>r.clave)::int;
    if v_n > 0 then
      v_partes := v_partes || (v_n || ' ' || case when v_n = 1 then r.singular else r.plural end);
    end if;
  end loop;

  if cardinality(v_partes) > 0 then
    raise exception 'No se puede eliminar % porque tiene %. Archivalo: deja de aparecer para pedidos nuevos y conserva su historia.',
      v_nombre,
      case when cardinality(v_partes) = 1 then v_partes[1]
           else array_to_string(v_partes[1:cardinality(v_partes) - 1], ', ') || ' y ' || v_partes[cardinality(v_partes)] end;
  end if;

  delete from proveedores where id = p_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.compras_marcar_plantilla_default(p_plantilla_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tipo text;
  v_activo boolean;
begin
  if not _proveedores_gestionar() then
    raise exception 'No autorizado';
  end if;

  select tipo, activo into v_tipo, v_activo
  from compras_plantillas_mensaje where id = p_plantilla_id for update;
  if not found then
    raise exception 'La plantilla no existe';
  end if;
  if not v_activo then
    raise exception 'Activá la plantilla antes de marcarla como predeterminada.';
  end if;

  update compras_plantillas_mensaje
     set es_default = false, updated_at = now()
   where tipo = v_tipo and es_default and id <> p_plantilla_id;
  update compras_plantillas_mensaje
     set es_default = true, updated_at = now()
   where id = p_plantilla_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_generar_recurrentes(p_hasta date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hasta  date := coalesce(p_hasta, (now() at time zone 'America/Argentina/Buenos_Aires')::date);
  v_r      gastos_recurrentes%rowtype;
  v_mes    date;
  v_fecha  date;
  v_monto  numeric;
  v_n      int := 0;
begin
  if not (_gastos_puede_sistema() or _gastos_cargar() or _gastos_config()) then
    raise exception 'No tenés permiso para generar los gastos que se repiten.';
  end if;
  -- Dos aperturas a la vez no generan dos veces (además del índice único).
  perform pg_advisory_xact_lock(hashtext('gastos_recurrentes'));

  for v_r in select * from gastos_recurrentes where activo loop
    v_mes := greatest(date_trunc('month', v_r.desde)::date, (date_trunc('month', v_hasta) - interval '11 months')::date);
    while v_mes <= v_hasta loop
      v_fecha := _gastos_dia_del_periodo(v_mes, v_r.dia_del_mes);
      exit when v_fecha > v_hasta or (v_r.hasta is not null and v_fecha > v_r.hasta);
      if v_fecha >= v_r.desde
         and not _periodo_cerrado(to_char(v_mes, 'YYYY-MM'))
         and not exists (select 1 from gastos where recurrente_id = v_r.id and periodo = to_char(v_mes, 'YYYY-MM')) then
        -- Monto variable: el del último que se generó (ya corregido, si lo corrigieron).
        v_monto := v_r.monto;
        if v_r.monto_variable then
          select g.monto into v_monto from gastos g
          where g.recurrente_id = v_r.id order by g.periodo desc limit 1;
          v_monto := coalesce(v_monto, v_r.monto);
        end if;
        insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, observaciones,
                            created_by, origen, recurrente_id, periodo, a_confirmar, fecha_vencimiento)
        values (v_fecha, v_r.local, v_r.cuenta, v_r.proveedor_id, v_monto, v_r.forma_pago,
                'Pendiente de pago', concat_ws(E'\n', v_r.nombre, nullif(btrim(v_r.observaciones), '')),
                v_r.creado_por, 'recurrente', v_r.id, to_char(v_mes, 'YYYY-MM'), v_r.monto_variable,
                case when v_r.dias_para_vencer is not null then v_fecha + v_r.dias_para_vencer end)
        on conflict do nothing;
        if found then v_n := v_n + 1; end if;
      end if;
      v_mes := (v_mes + interval '1 month')::date;
    end loop;
  end loop;
  return jsonb_build_object('generados', v_n);
end;
$function$;


-- ---------------------------------------------------------------------------- 6. el rol
insert into public.roles (key, nombre, color, es_sistema)
values ('administracion_tesoreria', 'Administración y Tesorería', '#38bdf8', false)
on conflict (key) do nothing;
insert into public.rol_areas (rol_key, area) values ('administracion_tesoreria', 'administracion') on conflict do nothing;
insert into public.rol_permisos (rol_key, permiso)
select 'administracion_tesoreria', p from unnest(array[
  'pantalla:dashboard', 'pantalla:tareas',
  'pantalla:gastos', 'pantalla:gastos_pendientes', 'pantalla:gastos_recurrentes', 'pantalla:gastos_clasificar',
  'pantalla:plan_cuentas', 'pantalla:resumen',
  'pantalla:cajas', 'pantalla:formas_pago', 'pantalla:unidades', 'pantalla:clientes', 'pantalla:proveedores',
  'pantalla:compras-pedidos', 'pantalla:compras-facturas',
  'gastos.cargar', 'gastos.pagar', 'gastos.anular',
  'tesoreria.ver', 'tesoreria.gestionar', 'clientes.ver_cc',
  'compras.ver_plata', 'compras.facturas'
]) p
where exists (select 1 from public.permisos_catalogo c where c.clave = p)
on conflict do nothing;

-- ---------------------------------------------------------------------------- 7. Ceci
-- Pasa de Admin al rol nuevo. «Cerrar meses» es reservada (no va en un rol): se le da a ella.
-- Si no está (otra base), no hace nada.
update public.profiles set rol = 'administracion_tesoreria'
where nombre = 'Cecilia Cabrera' and rol = 'admin' and estado = 'activo';
insert into public.persona_permisos (persona_id, permiso, efecto)
select pr.id, 'gastos.cerrar_mes', 'agregar' from public.profiles pr
where pr.nombre = 'Cecilia Cabrera' and pr.rol = 'administracion_tesoreria'
  and not exists (select 1 from public.persona_permisos pp where pp.persona_id = pr.id and pp.permiso = 'gastos.cerrar_mes');
