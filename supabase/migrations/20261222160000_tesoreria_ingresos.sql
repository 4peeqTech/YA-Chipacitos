-- T6 del plan de cierre de Gastos: ingresos en Tesorería (aportes y préstamos).
-- Un ingreso es un movimiento sin cuenta de origen: la plata entra a una cuenta
-- (banco, caja, Mercado Pago) desde afuera, y se imputa a una cuenta del plan
-- de Pasivo o Patrimonio neto (Capital y aportes, Préstamos). Suma al saldo de
-- la cuenta destino y no va al resultado. Se anula como los demás movimientos
-- (movimientos_anular). Reversión: docs/gastos/down/20261222160000_tesoreria_ingresos.sql

-- 1. La tabla: origen opcional solo para el ingreso, y la cuenta del plan.
alter table public.movimientos_cuentas alter column cuenta_origen drop not null;
alter table public.movimientos_cuentas
  add column if not exists cuenta text references public.plan_cuentas(codigo) on update cascade on delete restrict;
alter table public.movimientos_cuentas drop constraint if exists movimientos_cuentas_tipo_check;
alter table public.movimientos_cuentas add constraint movimientos_cuentas_tipo_check
  check (tipo in ('transferencia', 'rendicion_efectivo', 'deposito', 'extraccion', 'pago_tarjeta', 'ingreso'));
alter table public.movimientos_cuentas drop constraint if exists movimientos_cuentas_ingreso_check;
alter table public.movimientos_cuentas add constraint movimientos_cuentas_ingreso_check
  check (case when tipo = 'ingreso' then cuenta_origen is null and cuenta is not null
              else cuenta_origen is not null and cuenta is null end);

-- 2. Cómo se lee en el detalle de la cuenta: «Ingreso · Capital y aportes · nota».
create or replace function public._movimiento_descripcion(p_tipo text, p_salida boolean, p_otra text, p_motivo text)
 returns text
 language sql
 immutable
as $function$
  select case p_tipo
           when 'ingreso' then 'Ingreso · '
           when 'rendicion_efectivo' then case when p_salida then 'Rendición de efectivo a ' else 'Rendición de efectivo de ' end
           when 'deposito' then case when p_salida then 'Depósito en ' else 'Depósito desde ' end
           when 'extraccion' then case when p_salida then 'Extracción a ' else 'Extracción de ' end
           when 'pago_tarjeta' then case when p_salida then 'Pago de la tarjeta ' else 'Pago de la tarjeta desde ' end
           else case when p_salida then 'Transferencia a ' else 'Transferencia de ' end
         end || p_otra || coalesce(' · ' || nullif(btrim(p_motivo), ''), '');
$function$;

-- 3. Saldos: el ingreso solo tiene el lado de la cuenta destino.
create or replace view public.v_cuentas_movimientos as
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
            'movimiento'::text AS text,
            'movimientos_cuentas'::text AS text,
            m.id,
            _movimiento_descripcion(m.tipo, true, d_1.nombre, m.motivo) AS _movimiento_descripcion,
            - m.importe,
            m.created_at
           FROM movimientos_cuentas m
             JOIN cajas d_1 ON d_1.id = m.cuenta_destino
          WHERE m.anulado_en IS NULL AND m.cuenta_origen IS NOT NULL
        UNION ALL
         SELECT m.cuenta_destino,
            m.fecha,
            1,
            'movimiento'::text AS text,
            'movimientos_cuentas'::text AS text,
            m.id,
            _movimiento_descripcion(m.tipo, false, COALESCE(o.nombre, pc.nombre), m.motivo) AS _movimiento_descripcion,
            m.importe,
            m.created_at
           FROM movimientos_cuentas m
             LEFT JOIN cajas o ON o.id = m.cuenta_origen
             LEFT JOIN plan_cuentas pc ON pc.codigo = m.cuenta
          WHERE m.anulado_en IS NULL
        UNION ALL
         SELECT c_1.id,
            p.fecha,
            1,
            'pago'::text AS text,
            'pagos'::text AS text,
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
            'cheque'::text AS text,
            'cheques'::text AS text,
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
            'cheque'::text AS text,
            'cheques'::text AS text,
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
            'cheque'::text AS text,
            'cheques'::text AS text,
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
            'cobro'::text AS text,
            'cobros'::text AS text,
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
            'cobro_fudo'::text AS text,
            'fudo_cobros_dia'::text AS text,
            f.id,
            ((
                CASE
                    WHEN f.caja_fudo = 'Posberry'::text THEN 'Cobros Posberry · '::text
                    ELSE 'Cobros Fudo · '::text
                END || f.local) || ' · '::text) || f.medio,
            f.importe,
            f.actualizado_en
           FROM fudo_cobros_dia f
             JOIN cuentas_medios_fudo m ON m.local = f.local AND m.medio = f.medio
          WHERE m.cuenta_id IS NOT NULL
        UNION ALL
         SELECT a.cuenta_id,
            a.fecha,
            2,
            'ajuste'::text AS text,
            'ajustes_saldo'::text AS text,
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

-- 4. Los anulados del detalle de la cuenta (mismo cambio).
CREATE OR REPLACE FUNCTION public.cuentas_movimientos(p_cuenta uuid, p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date)
 RETURNS TABLE(orden bigint, fecha date, tipo text, documento text, documento_id uuid, descripcion text, importe numeric, acumulado numeric, anulado boolean, anulado_motivo text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver los saldos.';
  end if;
  return query
  with vivos as (
    select v.fecha, v.orden_dia, v.creado, v.tipo, v.documento, v.documento_id, v.descripcion, v.importe,
           sum(v.importe) over (order by v.fecha, v.orden_dia, v.creado, v.documento_id rows unbounded preceding) as acumulado,
           false as anulado, null::text as anulado_motivo
    from v_cuentas_movimientos v
    where v.cuenta_id = p_cuenta
  ),
  anulados as (
    select m.fecha, 1 as orden_dia, m.created_at as creado, 'movimiento'::text as tipo, 'movimientos_cuentas'::text as documento,
           m.id as documento_id,
           case when m.cuenta_origen = p_cuenta then _movimiento_descripcion(m.tipo, true, d.nombre, m.motivo)
                else _movimiento_descripcion(m.tipo, false, coalesce(o.nombre, pc.nombre), m.motivo) end as descripcion,
           case when m.cuenta_origen = p_cuenta then -m.importe else m.importe end as importe,
           null::numeric as acumulado, true as anulado, m.anulado_motivo
    from movimientos_cuentas m
    left join cajas o on o.id = m.cuenta_origen
    left join plan_cuentas pc on pc.codigo = m.cuenta
    join cajas d on d.id = m.cuenta_destino
    where m.anulado_en is not null and p_cuenta in (m.cuenta_origen, m.cuenta_destino)
    union all
    select a.fecha, 2, a.created_at, 'ajuste', 'ajustes_saldo', a.id, 'Ajuste · ' || a.motivo, a.diferencia,
           null::numeric, true, a.anulado_motivo
    from ajustes_saldo a
    where a.anulado_en is not null and a.cuenta_id = p_cuenta
  ),
  todo as (
    select * from vivos union all select * from anulados
  )
  select row_number() over (order by t.fecha, t.orden_dia, t.creado, t.documento_id),
         t.fecha, t.tipo, t.documento, t.documento_id, t.descripcion, t.importe, t.acumulado, t.anulado, t.anulado_motivo
  from todo t
  where (p_desde is null or t.fecha >= p_desde) and (p_hasta is null or t.fecha <= p_hasta)
  order by 1;
end;
$function$;

-- 5. Registrar un ingreso.
create or replace function public.ingresos_registrar(p_fecha date, p_destino uuid, p_importe numeric, p_cuenta text, p_motivo text default null)
 returns uuid
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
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
revoke all on function public.ingresos_registrar(date, uuid, numeric, text, text) from public, anon;
grant execute on function public.ingresos_registrar(date, uuid, numeric, text, text) to authenticated;
