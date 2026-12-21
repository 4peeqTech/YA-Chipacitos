-- Gastos de Goya e Ituzaingó con la cuenta del plan (22-12, reunión con Nico del 21-12).
--
-- El local carga el gasto como lo haría Ceci: con la cuenta del plan. Si ya lo pagó con la
-- caja del local, entra pagado; si no, entra «Pendiente de pago» y lo paga Ceci desde la agenda.
-- En los dos casos queda «a revisar»: Ceci confirma o cambia la cuenta (cambiarla la confirma).
-- El motivo de «sin ticket» pasa a ser opcional (como en Gastos, 20261222100000).
-- Down: docs/gastos/down/20261222110000_gastos_local_cuenta.sql

-- 1. La marca
alter table public.gastos add column if not exists revisar_cuenta boolean not null default false;
comment on column public.gastos.revisar_cuenta is
  '22-12: la cuenta la eligió el local (Goya, Ituzaingó); Administración la tiene que confirmar o cambiar.';

-- 2. Las vistas la muestran (al final, para no cambiar el orden de las columnas)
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
    (g.estado = ANY (ARRAY['Pendiente de pago'::text, 'Parcial'::text])) AND g.fecha_vencimiento < CURRENT_DATE AND g.comprobante_tipo IS DISTINCT FROM 'NC'::text AND (cu.uso_gastos IS NULL OR (cu.uso_gastos <> ALL (ARRAY['compra_interna'::text, 'solo_iva'::text]))) AS vencido,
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
    g.fudo_espera,
    g.revisar_cuenta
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

create or replace view public.v_gastos as
  select * from public.v_gastos_todos where not en_espera;

-- 3. Cambiar la cuenta (si no es quien la cargó) la da por revisada
create or replace function public._gastos_revisar_limpiar()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if old.revisar_cuenta and new.revisar_cuenta and new.cuenta is distinct from old.cuenta
     and auth.uid() is distinct from old.created_by then
    new.revisar_cuenta := false;
  end if;
  return new;
end $$;
drop trigger if exists gastos_revisar_limpiar on public.gastos;
create trigger gastos_revisar_limpiar before update of cuenta on public.gastos
  for each row execute function public._gastos_revisar_limpiar();

-- 4. Confirmar la cuenta sin cambiarla
create or replace function public.gastos_revisar_confirmar(p_id uuid)
returns void
language plpgsql volatile security definer set search_path = public as $$
declare
  v_g gastos%rowtype;
begin
  if not _gastos_cargar() then
    raise exception 'No tenés permiso para clasificar gastos.';
  end if;
  select * into v_g from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Recargá la página.';
  end if;
  if v_g.cuenta is null then
    raise exception 'Elegí la cuenta antes de confirmarla.';
  end if;
  update gastos set revisar_cuenta = false where id = p_id and revisar_cuenta;
end $$;
revoke execute on function public.gastos_revisar_confirmar(uuid) from public, anon;
grant execute on function public.gastos_revisar_confirmar(uuid) to authenticated;

-- 5. Lo que el local ve de sus gastos
create or replace function public.gastos_local_listar(p_local text, p_mes text)
returns table (id uuid, fecha date, monto numeric, estado text, detalle text, origen text, cargado_por text,
               mio boolean, con_ticket boolean, clasificado boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (_gastos_cargar_local(p_local) or _gastos_ver()) then
    raise exception 'No tenés permiso para ver los gastos de %.', p_local;
  end if;
  if p_mes is null or p_mes !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'El mes va como AAAA-MM.';
  end if;
  return query
  select g.id, g.fecha, g.monto, g.estado,
         coalesce(nullif(g.observaciones, ''), nullif(g.fudo_descripcion, ''), cu.nombre, g.categoria, 'Gasto'),
         g.origen, pc.nombre,
         g.created_by = auth.uid(),
         exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = g.id and p.comprobante_url is not null)
           or exists (select 1 from gastos_adjuntos x where x.gasto_id = g.id),
         -- 22-12: uno del local está «clasificado» cuando Administración revisó su cuenta.
         case when g.origen = 'local' then g.cuenta is not null and not g.revisar_cuenta else g.cuenta is not null end
  from gastos g
  left join plan_cuentas cu on cu.codigo = g.cuenta
  left join profiles pc on pc.id = g.created_by
  where g.local = btrim(p_local)
    and not g.en_espera
    and to_char(g.fecha, 'YYYY-MM') = p_mes
  order by g.fecha desc, g.created_at desc;
end $$;

-- 6. Cargar: con cuenta; pagado con la caja o pendiente
create or replace function public.gastos_local_cargar(p jsonb)
returns uuid
language plpgsql volatile security definer set search_path = public as $$
declare
  v_local   text := nullif(btrim(p->>'local'), '');
  v_fecha   date := nullif(p->>'fecha', '')::date;
  v_monto   numeric := round(nullif(p->>'monto', '')::numeric, 2);
  v_detalle text := nullif(btrim(p->>'detalle'), '');
  v_prov    text := nullif(btrim(p->>'proveedor'), '');
  v_comp    text := coalesce(nullif(btrim(p->>'comprobante'), ''), 'ticket');
  v_numero  text := _comprobante_normalizar(p->>'numero');
  v_motivo  text := nullif(btrim(p->>'motivo_sin'), '');
  v_ticket  text := nullif(btrim(p->>'ticket'), '');
  v_cuenta  text := nullif(btrim(p->>'cuenta'), '');
  -- Sin el dato (pantalla vieja), como antes: pagado con la caja.
  v_pagado  boolean := coalesce((p->>'pagado')::boolean, true);
  v_caja    uuid;
  v_id      uuid;
begin
  if v_local is null then
    raise exception 'No sabemos de qué local es el gasto. Recargá la página.';
  end if;
  if not _gastos_cargar_local(v_local) then
    raise exception 'No tenés permiso para cargar gastos de %.', v_local;
  end if;
  if v_fecha is null then
    raise exception 'Elegí la fecha del gasto.';
  end if;
  if v_fecha > _hoy_ar() then
    raise exception 'La fecha no puede ser posterior a hoy.';
  end if;
  if v_monto is null or v_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a 0.';
  end if;
  if v_detalle is null then
    raise exception 'Contá qué se compró o qué se pagó.';
  end if;
  if v_cuenta is null then
    raise exception 'Elegí el tipo de gasto.';
  end if;
  if not _gastos_cuenta_valida(v_cuenta) then
    raise exception 'La cuenta % no existe o no se puede usar para gastos.', v_cuenta;
  end if;
  if v_comp not in ('ticket', 'sin_factura') then
    raise exception 'Elegí si hay ticket o factura.';
  end if;
  if v_ticket is not null and v_ticket not like 'locales/%' then
    raise exception 'La foto del ticket no se subió bien. Probá de nuevo.';
  end if;
  if v_pagado then
    select c.id into v_caja from cajas c
    where c.unidad = v_local and c.tipo = 'efectivo' and coalesce(c.activo, true)
    order by c.saldo_inicial is null, c.nombre limit 1;
    if v_caja is null then
      raise exception '% no tiene caja de efectivo. Pedile a Administración que la cargue en Parámetros › Cuentas.', v_local;
    end if;
  end if;

  insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, observaciones,
                      created_by, origen, periodo, comprobante_tipo, comprobante_numero, comprobante_motivo, sin_proveedor_motivo,
                      revisar_cuenta)
  values (v_fecha, v_local, v_cuenta, null, v_monto, case when v_pagado then 'Efectivo' else 'Transferencia' end, 'Pendiente de pago',
          v_detalle || coalesce(E'\nProveedor: ' || v_prov, ''),
          auth.uid(), 'local', to_char(v_fecha, 'YYYY-MM'),
          v_comp, case when v_comp = 'ticket' then v_numero end, case when v_comp = 'sin_factura' then v_motivo end,
          case when v_pagado then 'Gasto en efectivo cargado por el local' else 'Gasto cargado por el local, sin pagar' end,
          true)
  returning id into v_id;
  perform _gastos_reparto_guardar(v_id, v_local, v_monto, null);
  perform _gastos_vencimientos_guardar(v_id, v_monto, _gastos_vencimientos_por_plazo(null, v_fecha, v_monto, null));
  if v_pagado then
    perform _pago_crear(v_fecha, null, 'Efectivo', v_caja, v_monto, v_ticket, 'app', null, v_id, v_monto);
  elsif v_ticket is not null then
    insert into gastos_adjuntos (gasto_id, ruta, nombre, subido_por) values (v_id, v_ticket, 'Ticket del local', auth.uid());
  end if;
  perform gastos_recalcular_estado(v_id);
  return v_id;
end $$;

-- 7. Anular: el que lo cargó, mientras Administración no lo haya revisado ni pagado
create or replace function public.gastos_local_anular(p_id uuid, p_motivo text)
returns void
language plpgsql volatile security definer set search_path = public as $$
declare
  v_g gastos%rowtype;
begin
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Contá por qué se anula el gasto.';
  end if;
  select * into v_g from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Recargá la página.';
  end if;
  if not _gastos_cargar_local(v_g.local) then
    raise exception 'No tenés permiso para anular gastos de %.', v_g.local;
  end if;
  if v_g.estado = 'Anulado' then
    return;
  end if;
  if v_g.created_by is distinct from auth.uid() and not _gastos_cargar() then
    raise exception 'Solo quien cargó el gasto lo puede anular.';
  end if;
  if v_g.origen <> 'local' or (v_g.cuenta is not null and not v_g.revisar_cuenta) then
    raise exception 'Administración ya revisó este gasto: pediles que lo anulen.';
  end if;
  if exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id
             where a.gasto_id = p_id and p.anulado_en is null and p.registrado_por is distinct from v_g.created_by) then
    raise exception 'Administración ya pagó este gasto: pediles que lo anulen.';
  end if;
  perform _motivo(p_motivo);
  update pagos set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo)
  where anulado_en is null and id in (select a.pago_id from gastos_pagos a where a.gasto_id = p_id)
    and not exists (select 1 from gastos_pagos b where b.pago_id = pagos.id and b.gasto_id <> p_id);
  update gastos set estado = 'Anulado', anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo)
  where id = p_id;
  perform _motivo(null);
end $$;
