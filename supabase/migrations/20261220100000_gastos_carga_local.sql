-- Gastos en efectivo cargados por el local (20-12), para la salida de la semana del 28.
--
-- Nico (respuesta 14): en los locales que no usan Fudo (Goya e Ituzaingó) hace falta un
-- usuario por local para cargar los gastos que se pagan con la caja. Sin eso, el efectivo
-- que tendría que haber no cierra con lo que rinden.
--
-- Se da por persona la acción «Cargar los gastos en efectivo de su local»: en la práctica, a
-- la cuenta de local de Goya y de Ituzaingó. Esa persona solo ve y carga los gastos de su
-- local (el de su cuenta de local o las sucursales que tiene asignadas). La carga es simple:
-- fecha, monto, qué se compró, el proveedor si lo sabe, y el ticket. Queda pagada en efectivo
-- con la caja del local y sin cuenta: Ceci la clasifica, como los gastos de Fudo.

-- 1. El permiso
insert into public.permisos_catalogo (clave, tipo, area, nombre, solo_admin) values
  ('gastos.cargar_local', 'accion', 'locales', 'Cargar los gastos en efectivo de su local', false)
on conflict (clave) do update set tipo = excluded.tipo, area = excluded.area, nombre = excluded.nombre, solo_admin = excluded.solo_admin;

-- 1b. Origen propio: como los de Fudo, llegan sin cuenta y los clasifica Administración.
alter table public.gastos drop constraint if exists gastos_origen_check;
alter table public.gastos add constraint gastos_origen_check check (origen in ('manual', 'factura', 'fudo', 'recurrente', 'local'));
alter table public.gastos drop constraint if exists gastos_clasificado_check;
alter table public.gastos add constraint gastos_clasificado_check check (origen in ('fudo', 'local') or cuenta is not null);

-- 2. Quién puede, en qué local
-- Es «su» local si es su cuenta de local o una sucursal que tiene asignada.
create or replace function public._mi_local(p_local text) returns boolean
language sql stable security definer set search_path = public as $$
  select es_admin() or exists (
    select 1 from locales_config lc
    where lc.sucursal = btrim(p_local)
      and (lc.cuenta_local_id = auth.uid()
           or lc.id in (select ps.local_config_id from persona_sucursales ps where ps.persona_id = auth.uid())));
$$;

create or replace function public._gastos_cargar_local(p_local text) returns boolean
language sql stable security definer set search_path = public as $$
  select _gastos_cargar() or (tiene_permiso('gastos.cargar_local') and _mi_local(p_local));
$$;
revoke execute on function public._mi_local(text) from public, anon;
revoke execute on function public._gastos_cargar_local(text) from public, anon;
grant execute on function public._mi_local(text), public._gastos_cargar_local(text) to authenticated;

-- 3. Los gastos del local en un mes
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
         g.cuenta is not null
  from gastos g
  left join plan_cuentas cu on cu.codigo = g.cuenta
  left join profiles pc on pc.id = g.created_by
  where g.local = btrim(p_local)
    and not g.en_espera
    and to_char(g.fecha, 'YYYY-MM') = p_mes
  order by g.fecha desc, g.created_at desc;
end $$;

-- 4. Cargar: pagado en efectivo con la caja del local, sin cuenta (la pone Administración).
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
  if v_comp not in ('ticket', 'sin_factura') then
    raise exception 'Elegí si hay ticket o factura.';
  end if;
  if v_comp = 'sin_factura' and v_motivo is null then
    raise exception 'Contá por qué no hay ticket.';
  end if;
  if v_ticket is not null and v_ticket not like 'locales/%' then
    raise exception 'La foto del ticket no se subió bien. Probá de nuevo.';
  end if;
  select c.id into v_caja from cajas c
  where c.unidad = v_local and c.tipo = 'efectivo' and coalesce(c.activo, true)
  order by c.saldo_inicial is null, c.nombre limit 1;
  if v_caja is null then
    raise exception '% no tiene caja de efectivo. Pedile a Administración que la cargue en Parámetros › Cuentas.', v_local;
  end if;

  insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, observaciones,
                      created_by, origen, periodo, comprobante_tipo, comprobante_numero, comprobante_motivo, sin_proveedor_motivo)
  values (v_fecha, v_local, null, null, v_monto, 'Efectivo', 'Pendiente de pago',
          v_detalle || coalesce(E'\nProveedor: ' || v_prov, ''),
          auth.uid(), 'local', to_char(v_fecha, 'YYYY-MM'),
          v_comp, case when v_comp = 'ticket' then v_numero end, case when v_comp = 'sin_factura' then v_motivo end,
          'Gasto en efectivo cargado por el local')
  returning id into v_id;
  perform _gastos_reparto_guardar(v_id, v_local, v_monto, null);
  perform _gastos_vencimientos_guardar(v_id, v_monto, _gastos_vencimientos_por_plazo(null, v_fecha, v_monto, null));
  perform _pago_crear(v_fecha, null, 'Efectivo', v_caja, v_monto, v_ticket, 'app', null, v_id, v_monto);
  perform gastos_recalcular_estado(v_id);
  return v_id;
end $$;

-- 5. Anular: el que lo cargó, mientras Administración no lo haya clasificado (y con el mes abierto).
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
  if v_g.origen <> 'local' or v_g.cuenta is not null then
    raise exception 'Administración ya clasificó este gasto: pediles que lo anulen.';
  end if;
  perform _motivo(p_motivo);
  update pagos set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo)
  where anulado_en is null and id in (select a.pago_id from gastos_pagos a where a.gasto_id = p_id)
    and not exists (select 1 from gastos_pagos b where b.pago_id = pagos.id and b.gasto_id <> p_id);
  update gastos set estado = 'Anulado', anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo)
  where id = p_id;
  perform _motivo(null);
end $$;

revoke execute on function public.gastos_local_listar(text, text) from public, anon;
revoke execute on function public.gastos_local_cargar(jsonb) from public, anon;
revoke execute on function public.gastos_local_anular(uuid, text) from public, anon;
grant execute on function public.gastos_local_listar(text, text) to authenticated;
grant execute on function public.gastos_local_cargar(jsonb) to authenticated;
grant execute on function public.gastos_local_anular(uuid, text) to authenticated;

-- 6. La foto del ticket: el local sube solo dentro de locales/ (leer, como siempre, lo lee Administración).
drop policy if exists "locales suben tickets" on storage.objects;
create policy "locales suben tickets" on storage.objects for insert to authenticated
  with check (bucket_id = 'comprobantes' and name like 'locales/%' and (select tiene_permiso('gastos.cargar_local')));
