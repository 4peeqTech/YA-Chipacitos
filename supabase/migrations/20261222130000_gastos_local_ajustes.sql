-- Ajustes de la carga de gastos del local (QA del 21-12 sobre 20261222110000).
--
-- 1. El local solo puede cargar cuentas de gasto (uso «gasto»): llamando a la función directo
--    se podía elegir una compra interna, que después la pagaba la liquidación.
-- 2. La marca «a revisar» se limpia cuando Administración edita el gasto (no solo la cuenta), y
--    solo si es una persona con permiso de cargar gastos: una actualización del sistema (sin
--    usuario) ya no lo da por revisado. Así el local no puede anular algo que Ceci ya editó.
-- Down: volver a las definiciones de 20261222110000_gastos_local_cuenta.sql.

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
  -- Si no viene, pagado con la caja (lo más común en los locales).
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
  -- QA 21-12: el local solo carga gastos (ni compras internas, ni solo IVA, ni retiros).
  if not exists (select 1 from plan_cuentas where codigo = v_cuenta and imputable and uso_gastos = 'gasto') then
    raise exception 'Elegí un tipo de gasto de la lista.';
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

create or replace function public._gastos_revisar_limpiar()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if old.revisar_cuenta and new.revisar_cuenta
     and auth.uid() is not null and auth.uid() is distinct from old.created_by
     and _gastos_cargar() then
    new.revisar_cuenta := false;
  end if;
  return new;
end $$;
drop trigger if exists gastos_revisar_limpiar on public.gastos;
create trigger gastos_revisar_limpiar
  before update of cuenta, monto, fecha, periodo, local, proveedor_id, comprobante_tipo, comprobante_numero,
                   comprobante_motivo, observaciones on public.gastos
  for each row execute function public._gastos_revisar_limpiar();
