-- Liquidación semanal simple (18-12), para la salida de la semana del 28.
--
-- Nico (respuestas 6 y 13): las compras de los locales a la fábrica se pagan con la
-- liquidación semanal: el local le rinde el efectivo a Ceci y el resto lo transfiere
-- desde su cuenta. Sin esto, al sacarlas de la agenda (etapa 0) quedaban sin pagar y
-- las cajas de los locales crecían sin parar.
--
-- Una liquidación de un local y una semana (lunes a domingo):
--   · registra las transferencias de verdad (Tesorería): el efectivo rendido de la caja
--     del local a la de quien lo recibe, y la transferencia desde su Mercado Pago o banco;
--   · da por pagadas sus compras internas, de la más vieja a la más nueva, con un pago de
--     forma «Liquidación» que NO mueve ninguna cuenta (la plata ya se movió arriba);
--   · lo que se paga de más queda a favor del local y se usa primero en la siguiente
--     (criterio 15 de la liquidación v3, que Nico aprobó).
-- La liquidación de apertura (el día de la salida) da por pagado todo lo anterior: ya se
-- liquidó con el Excel. Usa los importes que el local cargó en Fudo (sin lista de precios,
-- remito ni turnos: eso es la liquidación completa, después de la salida).

-- 1. La forma de pago «Liquidación»: no mueve cuentas y no se elige al pagar un gasto.
alter table public.formas_pago drop constraint if exists formas_pago_tipo_check;
alter table public.formas_pago add constraint formas_pago_tipo_check
  check (tipo in ('efectivo', 'transferencia', 'debito_automatico', 'cheque_propio', 'echeq_propio',
                  'cheque_terceros', 'echeq_terceros', 'tarjeta', 'saldo_a_favor', 'cta_cte', 'liquidacion'));
insert into public.formas_pago (nombre, tipo, activo)
values ('Liquidación', 'liquidacion', false)
on conflict (nombre) do update set tipo = 'liquidacion', activo = false;

-- 2. Las liquidaciones
create table if not exists public.liquidaciones_locales (
  id                   uuid primary key default gen_random_uuid(),
  -- Orden de registro: «la más nueva» no puede empatar (created_at sí, dentro de una transacción).
  orden                bigint generated always as identity,
  local                text not null,
  desde                date not null,
  hasta                date not null check (hasta >= desde),
  fecha                date not null,
  efectivo             numeric(14, 2) not null default 0 check (efectivo >= 0),
  transferencia        numeric(14, 2) not null default 0 check (transferencia >= 0),
  mov_efectivo_id      uuid references public.movimientos_cuentas(id),
  mov_transferencia_id uuid references public.movimientos_cuentas(id),
  pago_id              uuid not null references public.pagos(id),
  -- La del día de la salida: da por pagado lo anterior (liquidado con el Excel).
  apertura             boolean not null default false,
  nota                 text,
  registrado_por       uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at           timestamptz not null default now(),
  anulado_en           timestamptz,
  anulado_por          uuid references public.profiles(id) on delete set null,
  anulado_motivo       text
);
comment on table public.liquidaciones_locales is
  'Liquidación semanal simple (18-12): el efectivo rendido y la transferencia de un local pagan sus compras internas.';
create index if not exists liquidaciones_locales_local on public.liquidaciones_locales (local, orden desc);
create index if not exists liquidaciones_locales_desde on public.liquidaciones_locales (desde);

alter table public.liquidaciones_locales enable row level security;
drop policy if exists "liquidaciones_locales_lectura" on public.liquidaciones_locales;
create policy "liquidaciones_locales_lectura" on public.liquidaciones_locales for select to authenticated
  using ((select _tesoreria_ver()));
revoke all on table public.liquidaciones_locales from anon;
revoke insert, update, delete, truncate on table public.liquidaciones_locales from authenticated;

drop trigger if exists liquidaciones_locales_historial on public.liquidaciones_locales;
create trigger liquidaciones_locales_historial after insert or update or delete on public.liquidaciones_locales
  for each row execute function public.historial_registrar();

-- Qué liquidación aplicó cada peso (también el saldo a favor de una anterior que usó).
alter table public.gastos_pagos add column if not exists liquidacion_id uuid references public.liquidaciones_locales(id);
create index if not exists gastos_pagos_liquidacion on public.gastos_pagos (liquidacion_id) where liquidacion_id is not null;

-- 3. Piezas internas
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

-- 4. La semana: un renglón por local con compras internas pendientes, de la semana o liquidadas en ella.
create or replace function public.liquidacion_semana(p_desde date)
returns table (local text, debia numeric, semana numeric, a_favor numeric, a_pagar numeric, liquidado numeric,
               cuenta_efectivo uuid, cuenta_transferencia uuid)
language plpgsql stable security definer set search_path = public as $$
declare
  v_hasta date := p_desde + 6;
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver la liquidación.';
  end if;
  if p_desde is null or extract(isodow from p_desde) <> 1 then
    raise exception 'La semana empieza un lunes.';
  end if;
  return query
  with internas as (
    select g.id, g.local, g.fecha, g.monto, g.estado
    from gastos g
    join plan_cuentas cu on cu.codigo = g.cuenta and cu.uso_gastos = 'compra_interna'
    where g.estado <> 'Anulado' and not g.en_espera and g.comprobante_tipo is distinct from 'NC'
  ),
  locales as (
    select distinct i.local from internas i
    where i.fecha between p_desde and v_hasta
       or (i.estado in ('Pendiente de pago', 'Parcial') and i.fecha <= v_hasta)
    union
    select l.local from liquidaciones_locales l where l.desde = p_desde and l.anulado_en is null and not l.apertura
  )
  select lo.local,
         coalesce((select sum(i.monto - _gasto_pagado(i.id)) from internas i
                   where i.local = lo.local and i.fecha < p_desde and i.estado in ('Pendiente de pago', 'Parcial')), 0),
         coalesce((select sum(i.monto) from internas i where i.local = lo.local and i.fecha between p_desde and v_hasta), 0),
         _liquidacion_a_favor(lo.local),
         greatest(coalesce((select sum(p.saldo) from _liquidacion_pendientes(lo.local, v_hasta) p), 0) - _liquidacion_a_favor(lo.local), 0),
         coalesce((select sum(l.efectivo + l.transferencia) from liquidaciones_locales l
                   where l.local = lo.local and l.desde = p_desde and l.anulado_en is null and not l.apertura), 0),
         (select c.id from cajas c where c.unidad = lo.local and c.tipo = 'efectivo' and coalesce(c.activo, true) order by c.nombre limit 1),
         (select c.id from cajas c where c.unidad = lo.local and c.tipo in ('mercado_pago', 'banco') and coalesce(c.activo, true)
          order by c.tipo = 'mercado_pago' desc, c.nombre limit 1)
  from locales lo
  where lo.local is not null
  order by lo.local;
end $$;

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

-- 7. Apertura: el día de la salida, todo lo anterior queda pagado (se liquidó con el Excel). Solo Admin.
create or replace function public.liquidacion_apertura(p_hasta date, p_nota text default null)
returns jsonb
language plpgsql volatile security definer set search_path = public as $$
declare
  v_fecha date := _hoy_ar();
  v_txt   text := coalesce(nullif(btrim(p_nota), ''), 'Liquidado con el Excel antes de empezar a liquidar en el sistema');
  v_pago  uuid;
  v_id    uuid;
  v_n     int := 0;
  v_total numeric := 0;
  r       record;
begin
  if not es_admin() then
    raise exception 'La liquidación de apertura la hace un Admin.';
  end if;
  if p_hasta is null or p_hasta > v_fecha then
    raise exception 'Elegí hasta qué día está liquidado (no puede ser posterior a hoy).';
  end if;
  for r in
    select g.local, min(g.fecha) as desde, sum(g.monto - _gasto_pagado(g.id)) as total
    from gastos g
    join plan_cuentas cu on cu.codigo = g.cuenta and cu.uso_gastos = 'compra_interna'
    where g.estado in ('Pendiente de pago', 'Parcial') and not g.en_espera
      and g.comprobante_tipo is distinct from 'NC' and g.fecha <= p_hasta and g.local is not null
    group by g.local
    having sum(g.monto - _gasto_pagado(g.id)) > 0.004
  loop
    perform pg_advisory_xact_lock(hashtext('liquidacion:' || r.local));
    insert into pagos (fecha, proveedor_id, forma_pago, cuenta_id, importe, nota, origen)
    values (v_fecha, null, 'Liquidación', null, round(r.total, 2), 'Apertura ' || r.local || ' · ' || v_txt, 'app')
    returning id into v_pago;
    insert into liquidaciones_locales (local, desde, hasta, fecha, pago_id, apertura, nota)
    values (r.local, r.desde, p_hasta, v_fecha, v_pago, true, v_txt)
    returning id into v_id;
    perform _liquidacion_aplicar(r.local, p_hasta, v_pago, round(r.total, 2), v_id);
    v_n := v_n + 1;
    v_total := v_total + r.total;
  end loop;
  return jsonb_build_object('locales', v_n, 'total', round(v_total, 2));
end $$;

-- 8. Historial
create or replace function public.liquidaciones_listar(p_desde date default null)
returns table (id uuid, local text, desde date, hasta date, fecha date, efectivo numeric, transferencia numeric,
               aplicado numeric, apertura boolean, nota text, registrado_por_nombre text, created_at timestamptz,
               anulado_en timestamptz, anulado_motivo text, ultima boolean)
language plpgsql stable security definer set search_path = public as $$
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver la liquidación.';
  end if;
  return query
  select l.id, l.local, l.desde, l.hasta, l.fecha, l.efectivo, l.transferencia,
         coalesce((select sum(a.monto) from gastos_pagos a where a.liquidacion_id = l.id), 0),
         l.apertura, l.nota, pr.nombre, l.created_at, l.anulado_en, l.anulado_motivo,
         l.anulado_en is null and not exists (
           select 1 from liquidaciones_locales x where x.local = l.local and x.anulado_en is null and x.orden > l.orden)
  from liquidaciones_locales l
  left join profiles pr on pr.id = l.registrado_por
  where p_desde is null or l.desde = p_desde
  order by l.orden desc
  limit 300;
end $$;

revoke execute on function public.liquidacion_semana(date) from public, anon;
revoke execute on function public.liquidacion_registrar(jsonb) from public, anon;
revoke execute on function public.liquidacion_anular(uuid, text) from public, anon;
revoke execute on function public.liquidacion_apertura(date, text) from public, anon;
revoke execute on function public.liquidaciones_listar(date) from public, anon;
grant execute on function public.liquidacion_semana(date) to authenticated;
grant execute on function public.liquidacion_registrar(jsonb) to authenticated;
grant execute on function public.liquidacion_anular(uuid, text) to authenticated;
grant execute on function public.liquidacion_apertura(date, text) to authenticated;
grant execute on function public.liquidaciones_listar(date) to authenticated;

-- 9. «Pagado en el período» de Gastos, sin las compras internas
CREATE OR REPLACE FUNCTION public.gastos_resumen(p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_estado text DEFAULT 'todos'::text, p_local text DEFAULT NULL::text, p_q text DEFAULT NULL::text, p_origen text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with periodo as (
    select monto, costo, signo, uso_gastos, cuenta, origen from v_gastos
    where estado <> 'Anulado'
      and (p_desde is null or coalesce(periodo, to_char(fecha::timestamp, 'YYYY-MM')) >= to_char(p_desde, 'YYYY-MM'))
      and (p_hasta is null or coalesce(periodo, to_char(fecha::timestamp, 'YYYY-MM')) <= to_char(p_hasta, 'YYYY-MM'))
  )
  select jsonb_build_object(
    'espera_count', (select count(*) from v_gastos_todos where en_espera and estado <> 'Anulado'),
    'cambios_espera_count', (select count(*) from v_gastos_todos where not en_espera and fudo_espera is not null),
    -- Etapa 0: lo pendiente es lo que se le debe a un proveedor; las compras internas van aparte.
    'pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and uso_gastos is distinct from 'compra_interna'), 0),
    -- Cuántos falta pagar: una NC no se paga (el monto pendiente sí la resta).
    'pendientes_count', (select count(*) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and signo = 1 and uso_gastos is distinct from 'compra_interna'),
    'internas_pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and uso_gastos = 'compra_interna'), 0),
    'pagado_periodo', coalesce((
      select sum(a.monto)
      from gastos_pagos a
      join pagos p on p.id = a.pago_id
      join v_gastos g on g.id = a.gasto_id
      where p.anulado_en is null and g.estado <> 'Anulado'
        -- La liquidación de compras internas no es plata que sale: la plata se movió entre cuentas.
        and g.uso_gastos is distinct from 'compra_interna'
        and (p_desde is null or p.fecha >= p_desde) and (p_hasta is null or p.fecha <= p_hasta)
    ), 0),
    'total_periodo', coalesce((select sum(costo) from periodo where uso_gastos is null or uso_gastos = 'gasto'), 0),
    'gastos_periodo', (select count(*) from periodo where uso_gastos is null or uso_gastos = 'gasto'),
    'internas_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'compra_interna'), 0),
    'internas_count', (select count(*) from periodo where uso_gastos = 'compra_interna'),
    'otros_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'otro_pago'), 0),
    'otros_count', (select count(*) from periodo where uso_gastos = 'otro_pago'),
    'sin_clasificar_count', (select count(*) from periodo where cuenta is null),
    'filtrado_total', coalesce((select sum(signo * monto) from gastos_listar(p_desde, p_hasta, p_estado, p_local, p_q, p_origen, 'nuevos', p_cuenta) where estado <> 'Anulado'), 0)
  );
$function$;
