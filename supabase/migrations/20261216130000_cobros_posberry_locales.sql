-- Ventas de los locales con Posberry (pedido de Santiago, 16-12): Goya e Ituzaingó venden
-- con Posberry y tienen sus claves en Integraciones › Conexión Posberry. Sus ventas se suman
-- por día y medio de pago (lib/gastos/cobrosPosberry.ts) y entran por el mismo camino que
-- los cobros de Fudo (fudo_cobros_dia, con caja_fudo = 'Posberry'): suman a la cuenta de
-- cada medio, entran en la proyección y los va a usar la liquidación semanal.
-- La facturación sigue en Posberry: acá solo se lee.
--
-- 1. fudo_cobros_aplicar acepta un local con Fudo o con Posberry conectado (el resto, igual).
-- 2. En el detalle de una cuenta, esas líneas dicen «Cobros Posberry».
-- Definiciones tomadas de dev (16-12). Reversión: docs/gastos/down/.

CREATE OR REPLACE FUNCTION public.fudo_cobros_aplicar(p_local text, p_desde date, p_hasta date, p_filas jsonb, p_origen text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caja   uuid;
  v_mp     uuid;
  v_n      int;
  v_total  numeric;
  v_nuevos int;
  v_antes  jsonb;
  v_despues jsonb;
  v_meses  text[];
begin
  -- Una importación por local a la vez (el botón y el cron pueden coincidir): la segunda espera a la primera.
  perform pg_advisory_xact_lock(hashtext('fudo_cobros:' || p_local));
  -- 16-12: también los locales que venden con Posberry (Goya, Ituzaingó), con la conexión cargada.
  if not exists (select 1 from locales_config where sucursal = p_local and tiene_fudo)
     and not exists (select 1 from posberry_conexiones where uso = 'local' and local = p_local) then
    raise exception '% no tiene Fudo ni Posberry conectado.', p_local;
  end if;
  if p_desde is null or p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 62 then
    raise exception 'El rango de cobros de Fudo tiene que ser de hasta 62 días.';
  end if;
  if exists (select 1 from jsonb_array_elements(coalesce(p_filas, '[]'::jsonb)) x
             where (x->>'fecha')::date not between p_desde and p_hasta) then
    raise exception 'Una fila de cobros de Fudo está fuera del rango %–%.', p_desde, p_hasta;
  end if;

  -- G9: lo que había de meses cerrados, para ver si la importación lo cambia.
  v_antes := (select coalesce(jsonb_agg(jsonb_build_array(fecha, caja_fudo, medio, importe) order by fecha, caja_fudo, medio), '[]'::jsonb)
             from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta and _periodo_cerrado(fecha));
  delete from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta;
  insert into fudo_cobros_dia (local, fecha, caja_fudo, medio, importe)
  select p_local, (x->>'fecha')::date, coalesce(btrim(x->>'caja_fudo'), ''), btrim(x->>'medio'), round(sum((x->>'importe')::numeric), 2)
  from jsonb_array_elements(coalesce(p_filas, '[]'::jsonb)) x
  where nullif(btrim(x->>'medio'), '') is not null
  group by 1, 2, 3, 4;
  get diagnostics v_n = row_count;
  v_despues := (select coalesce(jsonb_agg(jsonb_build_array(fecha, caja_fudo, medio, importe) order by fecha, caja_fudo, medio), '[]'::jsonb)
             from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta and _periodo_cerrado(fecha));
  if v_despues is distinct from v_antes then
    select array_agg(distinct m order by m) into v_meses from (
      select to_char((x->>0)::date, 'YYYY-MM') m from jsonb_array_elements(v_antes || v_despues) x) s;
  end if;
  select coalesce(sum(importe), 0) into v_total from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta;

  -- Los medios nuevos, con la cuenta propuesta.
  select c.id into v_caja from locales_config l join cajas c on c.nombre = l.caja_default where l.sucursal = p_local;
  select min(c.id::text)::uuid into v_mp from cajas c where c.tipo = 'mercado_pago' and c.unidad = p_local and coalesce(c.activo, true)
  having count(*) = 1;
  insert into cuentas_medios_fudo (local, medio, cuenta_id, no_suma)
  select p_local, m.medio,
         case when m.medio ~* '^efectivo' then v_caja
              when m.medio ~* 'mercado ?pago|\mqr\M|transfer' then v_mp end,
         m.medio !~* '^efectivo|mercado ?pago|\mqr\M|transfer' and m.medio ~* 'tarjeta|d[eé]bito|cr[eé]dito|visa|master|pedidos ?ya|rappi'
  from (select distinct medio from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta) m
  on conflict (local, medio) do nothing;
  get diagnostics v_nuevos = row_count;

  insert into fudo_cobros_sync (local, origen, desde, hasta, ok, filas, total, meses_cerrados)
  values (p_local, p_origen, p_desde, p_hasta, true, v_n, v_total, v_meses);
  return jsonb_build_object('filas', v_n, 'total', v_total, 'medios_nuevos', v_nuevos, 'meses_cerrados', to_jsonb(v_meses));
end;
$function$;

create or replace view public.v_cuentas_movimientos with (security_invoker=true) as
 WITH docs AS (
         SELECT c_1.id AS cuenta_id,
            c_1.saldo_inicial_fecha AS fecha,
            0 AS orden_dia,
            'saldo_inicial'::text AS tipo,
            'cajas'::text AS documento,
            c_1.id AS documento_id,
            'Saldo inicial'::text AS descripcion,
            c_1.saldo_inicial AS importe,
            c_1.created_at AS creado
           FROM cajas c_1
          WHERE c_1.saldo_inicial IS NOT NULL
        UNION ALL
         SELECT m.cuenta_origen,
            m.fecha,
            1,
            'movimiento'::text,
            'movimientos_cuentas'::text,
            m.id,
            _movimiento_descripcion(m.tipo, true, d_1.nombre, m.motivo) AS _movimiento_descripcion,
            - m.importe,
            m.created_at
           FROM movimientos_cuentas m
             JOIN cajas d_1 ON d_1.id = m.cuenta_destino
          WHERE m.anulado_en IS NULL
        UNION ALL
         SELECT m.cuenta_destino,
            m.fecha,
            1,
            'movimiento'::text,
            'movimientos_cuentas'::text,
            m.id,
            _movimiento_descripcion(m.tipo, false, o.nombre, m.motivo) AS _movimiento_descripcion,
            m.importe,
            m.created_at
           FROM movimientos_cuentas m
             JOIN cajas o ON o.id = m.cuenta_origen
          WHERE m.anulado_en IS NULL
        UNION ALL
         SELECT c_1.id,
            p.fecha,
            1,
            'pago'::text,
            'pagos'::text,
            p.id,
            (('Pago a '::text || COALESCE(pr.nombre, ap.fudo_prov, 'sin proveedor'::text)) ||
                CASE
                    WHEN ap.n > 1 THEN (' · '::text || ap.n) || ' gastos'::text
                    ELSE COALESCE(' · '::text || ap.comp, ''::text)
                END) || COALESCE(' · '::text || p.forma_pago, ''::text),
            - p.importe,
            p.created_at
           FROM pagos p
             JOIN cajas c_1 ON c_1.id = p.cuenta_id
             LEFT JOIN proveedores pr ON pr.id = p.proveedor_id
             LEFT JOIN formas_pago f ON f.nombre = p.forma_pago
             LEFT JOIN LATERAL ( SELECT count(*) AS n,
                    min(g.comprobante_numero) AS comp,
                    min(NULLIF(g.fudo_proveedor, ''::text)) AS fudo_prov
                   FROM gastos_pagos a
                     JOIN gastos g ON g.id = a.gasto_id
                  WHERE a.pago_id = p.id) ap ON true
          WHERE p.anulado_en IS NULL AND _forma_mueve_cuenta(f.tipo, c_1.tipo)
        UNION ALL
         SELECT ch.cuenta_id,
            ch.debito_fecha,
            1,
            'cheque'::text,
            'cheques'::text,
            ch.id,
            ((('Débito '::text || _cheque_tipo_texto(ch.tipo)) || ' N° '::text) || ch.numero) || COALESCE(' · '::text || pr.nombre, ''::text),
            - ch.importe,
            ch.created_at
           FROM cheques ch
             LEFT JOIN pagos p ON p.id = ch.pago_id
             LEFT JOIN proveedores pr ON pr.id = p.proveedor_id
          WHERE (ch.tipo = ANY (ARRAY['propio'::text, 'echeq_propio'::text])) AND ch.estado = 'debitado'::text
        UNION ALL
         SELECT ch.deposito_cuenta_id,
            ch.deposito_fecha,
            1,
            'cheque'::text,
            'cheques'::text,
            ch.id,
            ((('Depósito '::text || _cheque_tipo_texto(ch.tipo)) || ' N° '::text) || ch.numero) || COALESCE(' · '::text || ch.librador, ''::text),
            ch.importe,
            ch.created_at
           FROM cheques ch
          WHERE (ch.tipo = ANY (ARRAY['terceros'::text, 'echeq_terceros'::text])) AND ch.deposito_fecha IS NOT NULL AND (ch.estado = ANY (ARRAY['depositado'::text, 'rechazado'::text]))
        UNION ALL
         SELECT ch.deposito_cuenta_id,
            ch.rechazo_fecha,
            1,
            'cheque'::text,
            'cheques'::text,
            ch.id,
            ((('Rechazo '::text || _cheque_tipo_texto(ch.tipo)) || ' N° '::text) || ch.numero) || COALESCE(' · '::text || ch.rechazo_motivo, ''::text),
            - ch.importe,
            ch.updated_at
           FROM cheques ch
          WHERE (ch.tipo = ANY (ARRAY['terceros'::text, 'echeq_terceros'::text])) AND ch.deposito_fecha IS NOT NULL AND ch.estado = 'rechazado'::text
        UNION ALL
         SELECT co.cuenta_id,
            co.fecha,
            1,
            'cobro'::text,
            'cobros'::text,
            co.id,
            ((('Cobro de '::text || cl.nombre) || COALESCE(' · '::text || co.concepto, ''::text)) || ' · '::text) || co.forma_pago,
            co.importe,
            co.created_at
           FROM cobros co
             JOIN clientes cl ON cl.id = co.cliente_id
          WHERE co.anulado_en IS NULL AND co.cuenta_id IS NOT NULL
        UNION ALL
         SELECT m.cuenta_id,
            f.fecha,
            1,
            'cobro_fudo'::text,
            'fudo_cobros_dia'::text,
            f.id,
            (((CASE WHEN f.caja_fudo = 'Posberry'::text THEN 'Cobros Posberry · '::text ELSE 'Cobros Fudo · '::text END || f.local) || ' · '::text) || f.medio),
            f.importe,
            f.actualizado_en
           FROM fudo_cobros_dia f
             JOIN cuentas_medios_fudo m ON m.local = f.local AND m.medio = f.medio
          WHERE m.cuenta_id IS NOT NULL
        UNION ALL
         SELECT a.cuenta_id,
            a.fecha,
            2,
            'ajuste'::text,
            'ajustes_saldo'::text,
            a.id,
            'Ajuste · '::text || a.motivo,
            a.diferencia,
            a.created_at
           FROM ajustes_saldo a
          WHERE a.anulado_en IS NULL
        )
 SELECT d.cuenta_id,
    d.fecha,
    d.orden_dia,
    d.tipo,
    d.documento,
    d.documento_id,
    d.descripcion,
    d.importe,
    d.creado
   FROM docs d
     JOIN cajas c ON c.id = d.cuenta_id
  WHERE c.saldo_inicial IS NOT NULL AND d.fecha >= c.saldo_inicial_fecha;
