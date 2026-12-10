-- Down de 20261210190000_gastos_tarjeta_qa: vuelve movimientos_registrar y tarjeta_resumenes de G8.
-- OJO: los pagos de resumen con deuda anterior quedan como movimientos sueltos (siguen sumando en la tarjeta).
begin;
drop function if exists public.movimientos_registrar(date, uuid, uuid, numeric, text, text, uuid[], numeric);
create function public.movimientos_registrar(
  p_fecha date,
  p_origen uuid,
  p_destino uuid,
  p_importe numeric,
  p_tipo text,
  p_motivo text default null,
  p_cuotas uuid[] default null
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_fecha date := coalesce(p_fecha, _hoy_ar());
  v_o     cajas%rowtype;
  v_d     cajas%rowtype;
  v_id    uuid;
  v_suma  numeric;
  r       record;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para mover plata entre cuentas.';
  end if;
  if p_tipo is null or p_tipo not in ('transferencia', 'rendicion_efectivo', 'deposito', 'extraccion', 'pago_tarjeta') then
    raise exception 'Elegí qué tipo de movimiento es.';
  end if;
  if p_tipo <> 'pago_tarjeta' and coalesce(cardinality(p_cuotas), 0) > 0 then
    raise exception 'Las cuotas van solo con el pago del resumen de una tarjeta.';
  end if;
  if p_origen is null or p_destino is null then
    raise exception 'Elegí de qué cuenta sale y en cuál entra.';
  end if;
  if p_origen = p_destino then
    raise exception 'Elegí dos cuentas distintas.';
  end if;
  if p_importe is null or p_importe <= 0 then
    raise exception 'El importe tiene que ser mayor que cero.';
  end if;
  if v_fecha > _hoy_ar() then
    raise exception 'La fecha no puede ser posterior a hoy.';
  end if;

  v_o := _cuenta_con_saldo(p_origen, v_fecha);
  v_d := _cuenta_con_saldo(p_destino, v_fecha);
  if v_o.tipo = 'tarjeta' then
    raise exception 'De una tarjeta no sale plata: se paga su resumen desde un banco o una caja.';
  end if;
  if v_d.tipo = 'tarjeta' and p_tipo <> 'pago_tarjeta' then
    raise exception 'A una tarjeta solo entra el pago del resumen (Agenda de pagos › Pagar resumen).';
  end if;
  if p_tipo = 'pago_tarjeta' then
    -- G8: el resumen cancela cuotas de esa tarjeta, y el importe es su suma.
    if v_d.tipo <> 'tarjeta' then
      raise exception 'El pago del resumen entra a una tarjeta.';
    end if;
    if coalesce(cardinality(p_cuotas), 0) = 0 then
      raise exception 'Elegí las cuotas que paga el resumen.';
    end if;
    perform 1 from tarjeta_cuotas where id = any(p_cuotas) order by id for update;
    if (select count(*) from tarjeta_cuotas where id = any(p_cuotas)) <> (select count(distinct x) from unnest(p_cuotas) x) then
      raise exception 'No encontramos alguna de las cuotas. Recargá la página.';
    end if;
    if exists (select 1 from tarjeta_cuotas q join pagos p on p.id = q.pago_id
               where q.id = any(p_cuotas) and (p.cuenta_id is distinct from v_d.id or p.anulado_en is not null)) then
      raise exception 'Las cuotas tienen que ser de % (y de compras sin anular).', v_d.nombre;
    end if;
    select q.nro, (select count(*) from tarjeta_cuotas z where z.pago_id = q.pago_id) as de, coalesce(pr.nombre, 'la compra') as prov into r
    from tarjeta_cuotas q join pagos p on p.id = q.pago_id left join proveedores pr on pr.id = p.proveedor_id
    where q.id = any(p_cuotas) and q.movimiento_id is not null order by q.mes, q.nro limit 1;
    if found then
      raise exception 'La cuota % de % de % ya está paga. Recargá la página.', r.nro, r.de, r.prov;
    end if;
    select sum(importe) into v_suma from tarjeta_cuotas where id = any(p_cuotas);
    if abs(round(p_importe, 2) - v_suma) > 0.004 then
      raise exception 'El importe (%) tiene que ser igual a la suma de las cuotas que paga (%).', _compras_pesos_txt(p_importe), _compras_pesos_txt(v_suma);
    end if;
  end if;
  if p_tipo = 'rendicion_efectivo' and (v_o.tipo <> 'efectivo' or v_d.tipo <> 'efectivo') then
    raise exception 'La rendición de efectivo va de una caja a otra.';
  end if;
  if p_tipo = 'deposito' and (v_o.tipo <> 'efectivo' or v_d.tipo = 'efectivo') then
    raise exception 'El depósito sale de una caja y entra en un banco o en Mercado Pago.';
  end if;
  if p_tipo = 'extraccion' and (v_o.tipo = 'efectivo' or v_d.tipo <> 'efectivo') then
    raise exception 'La extracción sale de un banco o de Mercado Pago y entra en una caja.';
  end if;

  insert into movimientos_cuentas (fecha, cuenta_origen, cuenta_destino, importe, tipo, motivo)
  values (v_fecha, p_origen, p_destino, round(p_importe, 2), p_tipo, nullif(btrim(p_motivo), ''))
  returning id into v_id;
  if p_tipo = 'pago_tarjeta' then
    update tarjeta_cuotas set movimiento_id = v_id where id = any(p_cuotas);
  end if;
  return v_id;
end;
$$;

create or replace function public.tarjeta_resumenes()
returns table (cuenta_id uuid, tarjeta text, mes date, cuotas int, importe numeric)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not (_puede_pagar() or _tesoreria_ver()) then
    raise exception 'No tenés permiso para ver los resúmenes de las tarjetas.';
  end if;
  return query
  select c.id, c.nombre, q.mes, count(*)::int, sum(q.importe)
  from tarjeta_cuotas q
  join pagos p on p.id = q.pago_id
  join cajas c on c.id = p.cuenta_id
  where q.movimiento_id is null and p.anulado_en is null
  group by c.id, c.nombre, q.mes
  order by q.mes, c.nombre;
end;
$$;

drop function if exists public.tarjeta_deuda_anterior(uuid);
drop function if exists public._tarjeta_deuda_anterior(uuid);
alter table public.movimientos_cuentas drop constraint if exists movimientos_cuentas_deuda_anterior_check;
alter table public.movimientos_cuentas drop column if exists deuda_anterior;
revoke all on function public.movimientos_registrar(date, uuid, uuid, numeric, text, text, uuid[]) from public, anon;
grant execute on function public.movimientos_registrar(date, uuid, uuid, numeric, text, text, uuid[]) to authenticated;
delete from supabase_migrations.schema_migrations where version = '20261210190000';
commit;
