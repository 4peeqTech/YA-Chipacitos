-- Down de 20261222090000_liquidacion_elegir.sql: vuelve a las funciones de liquidacion_simple y gastos_tarjeta.
drop function if exists public.liquidacion_pendientes(text, date);
drop function if exists public._liquidacion_aplicar(text, date, uuid, numeric, uuid, uuid[]);
drop function if exists public._liquidacion_pendientes(text, date, uuid[]);
-- Lo que falta pagar de un gasto (las compras internas no son NC).
create or replace function public._liquidacion_pendientes(p_local text, p_hasta date)
returns table (gasto_id uuid, fecha date, saldo numeric)
language sql stable security definer set search_path = public as $$
  select g.id, g.fecha, g.monto - _gasto_pagado(g.id)
  from gastos g
  join plan_cuentas cu on cu.codigo = g.cuenta and cu.uso_gastos = 'compra_interna'
  where g.local = p_local
    and g.estado in ('Pendiente de pago', 'Parcial')
    and not g.en_espera
    and g.comprobante_tipo is distinct from 'NC'
    and (p_hasta is null or g.fecha <= p_hasta)
  order by g.fecha, g.created_at, g.id;
$$;

-- Aplica hasta p_disp de un pago a las compras internas pendientes, de la más vieja a la más nueva.
create or replace function public._liquidacion_aplicar(p_local text, p_hasta date, p_pago uuid, p_disp numeric, p_liq uuid)
returns numeric
language plpgsql volatile security definer set search_path = public as $$
declare
  v_disp  numeric := round(coalesce(p_disp, 0), 2);
  v_total numeric := 0;
  v_m     numeric;
  r       record;
begin
  for r in select * from _liquidacion_pendientes(p_local, p_hasta) loop
    exit when v_disp <= 0.004;
    continue when r.saldo <= 0.004;
    v_m := round(least(r.saldo, v_disp), 2);
    insert into gastos_pagos (pago_id, gasto_id, monto, liquidacion_id) values (p_pago, r.gasto_id, v_m, p_liq);
    perform gastos_recalcular_estado(r.gasto_id);
    v_disp := v_disp - v_m;
    v_total := v_total + v_m;
  end loop;
  return v_total;
end $$;

-- Lo que un local tiene a favor: lo pagado en liquidaciones que todavía no cubrió ninguna compra.
create or replace function public._liquidacion_a_favor(p_local text)
returns numeric
language sql stable security definer set search_path = public as $$
  select coalesce(sum(p.importe - coalesce((select sum(a.monto) from gastos_pagos a where a.pago_id = p.id), 0)), 0)
  from liquidaciones_locales l
  join pagos p on p.id = l.pago_id
  where l.local = p_local and l.anulado_en is null and p.anulado_en is null;
$$;

revoke execute on function public._liquidacion_pendientes(text, date) from public, anon, authenticated;
revoke execute on function public._liquidacion_aplicar(text, date, uuid, numeric, uuid) from public, anon, authenticated;
revoke execute on function public._liquidacion_a_favor(text) from public, anon, authenticated;
-- 5. Registrar
create or replace function public.liquidacion_registrar(p jsonb)
returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_local text := nullif(btrim(p->>'local'), '');
  v_desde date := nullif(p->>'desde', '')::date;
  v_hasta date;
  v_fecha date := coalesce(nullif(p->>'fecha', '')::date, _hoy_ar());
  v_ef    numeric := round(coalesce(nullif(p->>'efectivo', '')::numeric, 0), 2);
  v_tr    numeric := round(coalesce(nullif(p->>'transferencia', '')::numeric, 0), 2);
  v_nota  text := nullif(btrim(p->>'nota'), '');
  v_txt   text;
  v_mov_e uuid;
  v_mov_t uuid;
  v_pago  uuid;
  v_id    uuid;
  v_aplic numeric;
  v_o     cajas%rowtype;
  r       record;
begin
  if not (_puede_pagar() and _tesoreria_gestionar()) then
    raise exception 'No tenés permiso para liquidar: hace falta pagar gastos y mover plata en Tesorería.';
  end if;
  if v_local is null then
    raise exception 'Elegí el local.';
  end if;
  if v_desde is null or extract(isodow from v_desde) <> 1 then
    raise exception 'La semana empieza un lunes.';
  end if;
  v_hasta := v_desde + 6;
  if v_fecha > _hoy_ar() then
    raise exception 'La fecha no puede ser posterior a hoy.';
  end if;
  if v_ef < 0 or v_tr < 0 then
    raise exception 'El efectivo y la transferencia no pueden ser negativos.';
  end if;
  if v_ef + v_tr <= 0 then
    raise exception 'Cargá el efectivo rendido, la transferencia o los dos.';
  end if;
  -- Dos liquidaciones del mismo local a la vez no usan dos veces el mismo saldo a favor.
  perform pg_advisory_xact_lock(hashtext('liquidacion:' || v_local));

  v_txt := 'Liquidación ' || v_local || ' · semana del ' || to_char(v_desde, 'DD/MM');
  if v_ef > 0 then
    select * into v_o from cajas where id = nullif(p->>'efectivo_origen', '')::uuid;
    if not found or v_o.unidad is distinct from v_local then
      raise exception 'El efectivo sale de una cuenta de %.', v_local;
    end if;
    v_mov_e := movimientos_registrar(v_fecha, v_o.id, nullif(p->>'efectivo_destino', '')::uuid, v_ef, 'rendicion_efectivo', v_txt);
  end if;
  if v_tr > 0 then
    select * into v_o from cajas where id = nullif(p->>'transferencia_origen', '')::uuid;
    if not found or v_o.unidad is distinct from v_local then
      raise exception 'La transferencia sale de una cuenta de %.', v_local;
    end if;
    v_mov_t := movimientos_registrar(v_fecha, v_o.id, nullif(p->>'transferencia_destino', '')::uuid, v_tr, 'transferencia', v_txt);
  end if;

  insert into pagos (fecha, proveedor_id, forma_pago, cuenta_id, importe, nota, origen)
  values (v_fecha, null, 'Liquidación', null, v_ef + v_tr, coalesce(v_txt || ' · ' || v_nota, v_txt), 'app')
  returning id into v_pago;
  insert into liquidaciones_locales (local, desde, hasta, fecha, efectivo, transferencia, mov_efectivo_id, mov_transferencia_id, pago_id, nota)
  values (v_local, v_desde, v_hasta, v_fecha, v_ef, v_tr, v_mov_e, v_mov_t, v_pago, v_nota)
  returning id into v_id;

  -- Primero lo que quedó a favor de liquidaciones anteriores, después lo nuevo.
  for r in
    select l.pago_id, p2.importe - coalesce((select sum(a.monto) from gastos_pagos a where a.pago_id = p2.id), 0) as resto
    from liquidaciones_locales l join pagos p2 on p2.id = l.pago_id
    where l.local = v_local and l.id <> v_id and l.anulado_en is null and p2.anulado_en is null
    order by l.orden
  loop
    if r.resto > 0.004 then
      perform _liquidacion_aplicar(v_local, v_hasta, r.pago_id, r.resto, v_id);
    end if;
  end loop;
  v_aplic := _liquidacion_aplicar(v_local, v_hasta, v_pago, v_ef + v_tr, v_id);

  return jsonb_build_object('id', v_id, 'aplicado', v_aplic, 'a_favor', _liquidacion_a_favor(v_local),
                            'queda', coalesce((select sum(saldo) from _liquidacion_pendientes(v_local, v_hasta)), 0));
end $$;

-- 6. Anular: solo la más nueva del local (la siguiente pudo haber usado su saldo a favor).
create or replace function public.liquidacion_anular(p_id uuid, p_motivo text)
returns void
language plpgsql volatile security definer set search_path = public as $$
declare
  v_l liquidaciones_locales%rowtype;
  v_ultima uuid;
  r record;
begin
  if not (_puede_pagar() and _tesoreria_gestionar()) then
    raise exception 'No tenés permiso para anular liquidaciones.';
  end if;
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Contá por qué se anula la liquidación.';
  end if;
  select * into v_l from liquidaciones_locales where id = p_id for update;
  if not found then
    raise exception 'No encontramos esa liquidación. Recargá la página.';
  end if;
  if v_l.anulado_en is not null then
    raise exception 'Esa liquidación ya está anulada. Recargá la página.';
  end if;
  perform pg_advisory_xact_lock(hashtext('liquidacion:' || v_l.local));
  select id into v_ultima from liquidaciones_locales
  where local = v_l.local and anulado_en is null order by orden desc limit 1;
  if v_ultima <> p_id then
    raise exception 'Primero anulá la liquidación más nueva de %.', v_l.local;
  end if;

  -- El saldo a favor de liquidaciones anteriores que usó esta vuelve a quedar a favor.
  for r in select distinct gasto_id from gastos_pagos where liquidacion_id = p_id and pago_id <> v_l.pago_id loop
    delete from gastos_pagos where liquidacion_id = p_id and pago_id <> v_l.pago_id and gasto_id = r.gasto_id;
    perform gastos_recalcular_estado(r.gasto_id);
  end loop;
  perform pagos_anular(v_l.pago_id, p_motivo);
  if v_l.mov_efectivo_id is not null then
    perform movimientos_anular(v_l.mov_efectivo_id, p_motivo);
  end if;
  if v_l.mov_transferencia_id is not null then
    perform movimientos_anular(v_l.mov_transferencia_id, p_motivo);
  end if;
  perform _motivo(p_motivo);
  update liquidaciones_locales set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo) where id = p_id;
  perform _motivo(null);
end $$;
create or replace function public.pagos_anular(p_id uuid, p_motivo text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_p     pagos%rowtype;
  v_antes numeric;
  v_desp  numeric;
  v_txt   text;
  r       record;
begin
  if not (es_admin() or tiene_permiso('gastos.anular') or tiene_permiso('gastos.pagar')) then
    raise exception 'No tenés permiso para anular pagos.';
  end if;
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Contá por qué se anula el pago.';
  end if;
  -- Primero los gastos: así dos anulaciones del mismo pago van en fila.
  perform 1 from gastos where id in (select gasto_id from gastos_pagos where pago_id = p_id) order by id for update;
  select * into v_p from pagos where id = p_id for update;
  if not found then
    raise exception 'No encontramos ese pago. Recargá la página.';
  end if;
  if v_p.anulado_en is not null then
    raise exception 'Ese pago ya está anulado. Recargá la página para verlo al día.';
  end if;
  if v_p.origen = 'fudo' then
    raise exception 'Ese pago viene de Fudo: no se anula desde acá.';
  end if;
  perform 1 from cheques where pago_id = p_id order by id for update;
  select numero into v_txt from cheques where pago_id = p_id and estado = 'debitado' order by numero limit 1;
  if v_txt is not null then
    raise exception 'El cheque N° % ya se debitó: el pago no se anula. Si el banco lo devolvió, ajustá el saldo de la cuenta.', v_txt;
  end if;
  -- G8: una cuota ya pagada en un resumen ataja la anulación.
  perform 1 from tarjeta_cuotas where pago_id = p_id order by nro for update;
  if exists (select 1 from tarjeta_cuotas where pago_id = p_id and movimiento_id is not null) then
    raise exception 'Primero anulá el pago del resumen que pagó sus cuotas (Tesorería › Cuentas, en la tarjeta).';
  end if;
  if v_p.proveedor_id is not null then
    v_antes := proveedores_saldo_favor(v_p.proveedor_id);
  end if;
  perform _motivo(p_motivo);
  update pagos set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo) where id = p_id;
  -- Los propios entregados quedan anulados; los de terceros endosados vuelven a la cartera.
  update cheques set estado = 'anulado', anulado_motivo = btrim(p_motivo), updated_at = now()
  where pago_id = p_id and tipo in ('propio', 'echeq_propio') and estado = 'entregado';
  update cheques set estado = 'en_cartera', pago_id = null, updated_at = now()
  where pago_id = p_id and tipo in ('terceros', 'echeq_terceros') and estado = 'endosado';
  delete from tarjeta_cuotas where pago_id = p_id;
  perform _motivo(null);
  if v_p.proveedor_id is not null then
    v_desp := proveedores_saldo_favor(v_p.proveedor_id);
    if v_desp < -0.004 and v_desp < v_antes - 0.004 then
      raise exception 'Ese pago dejó saldo a favor que ya se usó en otro pago: anulá primero ese.';
    end if;
  end if;
  for r in select distinct gasto_id from gastos_pagos where pago_id = p_id loop
    perform gastos_recalcular_estado(r.gasto_id);
  end loop;
end;
$$;
revoke all on function public.pagos_anular(uuid, text) from public, anon;
grant execute on function public.pagos_anular(uuid, text) to authenticated;
