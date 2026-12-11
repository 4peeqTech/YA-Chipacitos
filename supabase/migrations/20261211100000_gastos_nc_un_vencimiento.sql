-- Una nota de crédito tiene un solo vencimiento (QA de la guía, 11-12).
--
-- Si el proveedor tenía plazos (30/60/90), la NC heredaba esos vencimientos y quedaba como
-- tres «A favor» en la Agenda: al elegir una sola, el pago decía «se usa entera» pero
-- descontaba un tercio. Ahora:
--   · _gastos_vencimientos_guardar deja una NC con un solo vencimiento (su fecha, el monto),
--     venga lo que venga del formulario;
--   · si una factura pasa a NC al editarla, el trigger hace lo mismo;
--   · _gastos_vencimiento_unico: el vencimiento de una NC sigue su fecha, no la de vencimiento;
--   · las NC que ya estaban partidas se juntan en una.

create or replace function public._gastos_nc_un_vencimiento(p_gasto uuid)
returns void language plpgsql volatile security definer set search_path = public as $$
declare
  v_g gastos%rowtype;
begin
  select * into v_g from gastos where id = p_gasto;
  if not found or v_g.comprobante_tipo is distinct from 'NC' or coalesce(v_g.monto, 0) <= 0 then
    return;
  end if;
  if not (select count(*) = 1 and bool_and(importe = v_g.monto and fecha is not distinct from v_g.fecha)
          from gastos_vencimientos where gasto_id = p_gasto) then
    delete from gastos_vencimientos where gasto_id = p_gasto;
    insert into gastos_vencimientos (gasto_id, nro, fecha, importe) values (p_gasto, 1, v_g.fecha, v_g.monto);
  end if;
  update gastos set fecha_vencimiento = v_g.fecha where id = p_gasto and fecha_vencimiento is distinct from v_g.fecha;
end $$;
revoke execute on function public._gastos_nc_un_vencimiento(uuid) from anon, authenticated, public;

CREATE OR REPLACE FUNCTION public._gastos_vencimientos_guardar(p_gasto_id uuid, p_monto numeric, p_vencimientos jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_it    jsonb;
  v_nro   integer := 0;
  v_suma  numeric := 0;
  v_min   date;
begin
  -- Una nota de crédito no se paga en cuotas: un solo vencimiento, su fecha, por el monto
  -- entero, aunque el proveedor tenga plazos o el formulario mande varios.
  if exists (select 1 from gastos where id = p_gasto_id and comprobante_tipo = 'NC') then
    perform _gastos_nc_un_vencimiento(p_gasto_id);
    return;
  end if;
  if p_vencimientos is null or jsonb_typeof(p_vencimientos) <> 'array' or jsonb_array_length(p_vencimientos) = 0 then
    raise exception 'Los vencimientos vienen mal armados. Recargá la página.';
  end if;
  if jsonb_array_length(p_vencimientos) > 24 then
    raise exception 'Hasta 24 vencimientos por gasto.';
  end if;
  delete from gastos_vencimientos where gasto_id = p_gasto_id;
  for v_it in select * from jsonb_array_elements(p_vencimientos) order by (value->>'fecha')::date nulls last loop
    v_nro := v_nro + 1;
    if coalesce((v_it->>'importe')::numeric, 0) <= 0 then
      raise exception 'Cada vencimiento tiene que tener un importe mayor a 0.';
    end if;
    if jsonb_array_length(p_vencimientos) > 1 and nullif(v_it->>'fecha', '') is null then
      raise exception 'Con más de un vencimiento, cada uno lleva su fecha.';
    end if;
    insert into gastos_vencimientos (gasto_id, nro, fecha, importe)
    values (p_gasto_id, v_nro, nullif(v_it->>'fecha', '')::date, round((v_it->>'importe')::numeric, 2));
    v_suma := v_suma + round((v_it->>'importe')::numeric, 2);
  end loop;
  if v_suma <> round(p_monto, 2) then
    raise exception 'Los vencimientos suman %, y el gasto es de %.', _compras_pesos_txt(v_suma), _compras_pesos_txt(round(p_monto, 2));
  end if;
  select min(fecha) into v_min from gastos_vencimientos where gasto_id = p_gasto_id;
  update gastos set fecha_vencimiento = v_min where id = p_gasto_id and fecha_vencimiento is distinct from v_min;
end;
$function$;

create or replace function public._gastos_nc_vencimiento_trigger()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform _gastos_nc_un_vencimiento(new.id);
  return new;
end $$;

drop trigger if exists gastos_nc_un_vencimiento on public.gastos;
create trigger gastos_nc_un_vencimiento after update of comprobante_tipo on public.gastos
  for each row when (new.comprobante_tipo = 'NC' and old.comprobante_tipo is distinct from 'NC')
  execute function public._gastos_nc_vencimiento_trigger();

-- El vencimiento único de una NC sigue su fecha.
CREATE OR REPLACE FUNCTION public._gastos_vencimiento_unico()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.monto is null or new.monto <= 0 then
    return new;
  end if;
  if tg_op = 'INSERT' then
    insert into gastos_vencimientos (gasto_id, nro, fecha, importe)
    values (new.id, 1, case when new.comprobante_tipo = 'NC' then new.fecha else new.fecha_vencimiento end, new.monto)
    on conflict (gasto_id, nro) do nothing;
  elsif (select count(*) from gastos_vencimientos where gasto_id = new.id) = 1 then
    -- Una NC vence el día de su fecha (no lleva plazo).
    update gastos_vencimientos
      set fecha = case when new.comprobante_tipo = 'NC' then new.fecha else new.fecha_vencimiento end, importe = new.monto
    where gasto_id = new.id
      and (fecha is distinct from case when new.comprobante_tipo = 'NC' then new.fecha else new.fecha_vencimiento end or importe <> new.monto);
  end if;
  return new;
end;
$function$;

-- Las NC que ya estaban partidas.
select _gastos_nc_un_vencimiento(g.id)
from gastos g
where g.comprobante_tipo = 'NC'
  and (select count(*) from gastos_vencimientos v where v.gasto_id = g.id) > 1;
