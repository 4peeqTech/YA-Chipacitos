-- Down de 20261211100000_gastos_nc_un_vencimiento. Las NC que se juntaron quedan con un vencimiento.
begin;
drop trigger if exists gastos_nc_un_vencimiento on public.gastos;
drop function if exists public._gastos_nc_vencimiento_trigger();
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
    values (new.id, 1, new.fecha_vencimiento, new.monto)
    on conflict (gasto_id, nro) do nothing;
  elsif (select count(*) from gastos_vencimientos where gasto_id = new.id) = 1 then
    update gastos_vencimientos set fecha = new.fecha_vencimiento, importe = new.monto
    where gasto_id = new.id and (fecha is distinct from new.fecha_vencimiento or importe <> new.monto);
  end if;
  return new;
end;
$function$;
drop function if exists public._gastos_nc_un_vencimiento(uuid);
delete from supabase_migrations.schema_migrations where version = '20261211100000';
commit;
