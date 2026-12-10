-- G9 · Mes cerrado.
--
-- Un mes cerrado no se toca: no se crea, edita, anula ni paga ningún gasto con
-- ese período de imputación, y no se registra ni anula ningún pago, cobro,
-- movimiento, ajuste o cambio de cheque con fecha en ese mes, hasta que alguien
-- con gastos.cerrar_mes lo reabra con un motivo.
--
-- El control va en triggers sobre las tablas que mueven plata (gastos y su
-- reparto, pagos, cobros, movimientos, ajustes y fechas de cheques): así vale
-- para todas las RPC que escriben (gastos_guardar, gastos_anular,
-- pagos_registrar, pagos_anular, cheques_marcar, cobros_*, movimientos_*,
-- cuentas_ajustar_saldo, ajustes_anular, la generación de recurrentes y las
-- facturas de compras) sin repetir el chequeo en cada una.
--
-- Pagar en diciembre un gasto de octubre se puede: el pago es de diciembre y
-- el gasto solo cambia de estado. Lo que no se puede es un pago con fecha de
-- octubre.
--
-- FUDO: lo que trae de un mes cerrado no se rechaza.
--   · Un gasto nuevo entra «en espera» (en_espera = true, no suma en ningún
--     total ni aparece en la agenda) con lo que mandó Fudo en fudo_espera.
--     Ceci elige el mes con gastos_espera_resolver: el mismo (reabriéndolo) o
--     uno abierto. Sus pagos se crean al resolver.
--   · Un cambio (monto, fecha, anulación) a un gasto de un mes cerrado no se
--     aplica: queda en fudo_espera y se aplica solo cuando el mes se reabre
--     (en la siguiente actualización de Fudo).
--   · Los cobros de Fudo se guardan igual y la importación queda marcada
--     (fudo_cobros_sync.meses_cerrados): Tesorería › Cuentas lo avisa.

-- ---------------------------------------------------------------------------
-- Períodos
-- ---------------------------------------------------------------------------

create table if not exists public.periodos (
  periodo       text primary key check (periodo ~ '^\d{4}-(0[1-9]|1[0-2])$'),
  -- Para el historial (historial_registrar usa la columna id).
  id            text generated always as (periodo) stored,
  estado        text not null default 'abierto' check (estado in ('abierto', 'cerrado')),
  cerrado_por   uuid references public.profiles(id) on delete set null,
  cerrado_en    timestamptz,
  reabierto_por uuid references public.profiles(id) on delete set null,
  reabierto_en  timestamptz,
  motivo        text,
  updated_at    timestamptz not null default now()
);
comment on table public.periodos is 'G9: meses cerrados. Un mes sin fila está abierto. Se cierra y reabre con periodos_cerrar / periodos_reabrir.';

alter table public.periodos enable row level security;
drop policy if exists "periodos_lectura" on public.periodos;
create policy "periodos_lectura" on public.periodos for select to authenticated using (true);
revoke all on table public.periodos from anon;
revoke insert, update, delete, truncate on table public.periodos from authenticated;

drop trigger if exists periodos_historial on public.periodos;
create trigger periodos_historial after insert or update or delete on public.periodos
  for each row execute function public.historial_registrar();

-- Lo que Fudo mandó y no se pudo aplicar por el mes cerrado.
alter table public.gastos add column if not exists fudo_espera jsonb;
comment on column public.gastos.en_espera is 'G9: gasto de Fudo de un mes cerrado. No suma en ningún total hasta que se elige el mes (gastos_espera_resolver).';
comment on column public.gastos.fudo_espera is 'G9: el ítem de Fudo que quedó sin aplicar por un mes cerrado (gasto nuevo en espera, o cambio pendiente).';

alter table public.fudo_cobros_sync add column if not exists meses_cerrados text[];
alter table public.fudo_cobros_sync add column if not exists aviso_visto_en timestamptz;
alter table public.fudo_cobros_sync add column if not exists aviso_visto_por uuid references public.profiles(id) on delete set null;
comment on column public.fudo_cobros_sync.meses_cerrados is 'G9: meses cerrados cuyos cobros cambiaron con esta importación (null = ninguno).';

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

-- El período de imputación de un gasto: el cargado, o el mes de la fecha.
create or replace function public._gasto_periodo(p_periodo text, p_fecha date)
returns text language sql immutable as $$
  select coalesce(nullif(btrim(p_periodo), ''), to_char(p_fecha, 'YYYY-MM'));
$$;

create or replace function public._periodo_cerrado(p_periodo text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from periodos where periodo = p_periodo and estado = 'cerrado');
$$;

create or replace function public._periodo_cerrado(p_fecha date)
returns boolean language sql stable security definer set search_path = public as $$
  select p_fecha is not null and _periodo_cerrado(to_char(p_fecha, 'YYYY-MM'));
$$;

-- Corta con «El mes AAAA-MM está cerrado» si el período está cerrado.
create or replace function public._periodo_abierto(p_periodo text)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if p_periodo is not null and _periodo_cerrado(p_periodo) then
    raise exception 'El mes % está cerrado: para cambiar algo de ese mes hay que reabrirlo en Gastos › Cerrar mes.', p_periodo
      using errcode = 'P0001', hint = 'mes_cerrado';
  end if;
end $$;

create or replace function public._periodo_abierto(p_fecha date)
returns void language sql stable security definer set search_path = public as $$
  select _periodo_abierto(to_char(p_fecha, 'YYYY-MM'));
$$;

create or replace function public._puede_cerrar_mes()
returns boolean language sql stable security definer set search_path = public as $$
  select tiene_permiso('gastos.cerrar_mes');
$$;

-- ---------------------------------------------------------------------------
-- Triggers de control
-- ---------------------------------------------------------------------------

-- Gastos: vale el período de imputación. Un gasto en espera no suma, así que
-- se puede tocar. Sin cambio de contenido (estado por un pago, marcas de Fudo)
-- tampoco se controla.
create or replace function public._gastos_periodo_controlar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  c_libres constant text[] := array['estado', 'fudo_sincronizado_en', 'fudo_estado', 'fudo_revisar', 'fudo_espera'];
begin
  if tg_op = 'INSERT' then
    if not new.en_espera then
      perform _periodo_abierto(_gasto_periodo(new.periodo, new.fecha));
    end if;
    return new;
  elsif tg_op = 'DELETE' then
    if not old.en_espera then
      perform _periodo_abierto(_gasto_periodo(old.periodo, old.fecha));
    end if;
    return old;
  end if;

  if old.en_espera and new.en_espera then
    return new;
  end if;
  if (to_jsonb(new) - c_libres) is not distinct from (to_jsonb(old) - c_libres)
     and (new.estado = 'Anulado') is not distinct from (old.estado = 'Anulado') then
    return new;
  end if;
  if not old.en_espera then
    perform _periodo_abierto(_gasto_periodo(old.periodo, old.fecha));
  end if;
  if not new.en_espera then
    perform _periodo_abierto(_gasto_periodo(new.periodo, new.fecha));
  end if;
  return new;
end $$;

drop trigger if exists gastos_zz_periodo on public.gastos;
create trigger gastos_zz_periodo before insert or update or delete on public.gastos
  for each row execute function public._gastos_periodo_controlar();

-- El reparto entre unidades es parte del gasto.
create or replace function public._gastos_reparto_periodo()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_g gastos%rowtype;
begin
  select * into v_g from gastos where id = coalesce(new.gasto_id, old.gasto_id);
  if found and not v_g.en_espera then
    perform _periodo_abierto(_gasto_periodo(v_g.periodo, v_g.fecha));
  end if;
  return coalesce(new, old);
end $$;

drop trigger if exists gastos_reparto_zz_periodo on public.gastos_reparto;
create trigger gastos_reparto_zz_periodo before insert or update or delete on public.gastos_reparto
  for each row execute function public._gastos_reparto_periodo();

-- Un gasto en espera no se paga hasta que se elige el mes.
create or replace function public._gastos_pagos_espera()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from gastos where id = new.gasto_id and en_espera) then
    raise exception 'Este gasto de Fudo está en espera: primero elegí a qué mes va.';
  end if;
  return new;
end $$;

drop trigger if exists gastos_pagos_zz_espera on public.gastos_pagos;
create trigger gastos_pagos_zz_espera before insert on public.gastos_pagos
  for each row execute function public._gastos_pagos_espera();

-- Documentos con fecha (pagos, cobros, movimientos, ajustes): vale su fecha.
-- Los argumentos del trigger son las columnas que se pueden cambiar igual.
create or replace function public._periodo_doc_controlar()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  v_libres text[] := array['created_at', 'updated_at'] || coalesce(tg_argv::text[], '{}'::text[]);
begin
  if tg_op = 'INSERT' then
    perform _periodo_abierto(new.fecha);
    return new;
  elsif tg_op = 'DELETE' then
    perform _periodo_abierto(old.fecha);
    return old;
  end if;
  if (to_jsonb(new) - v_libres) is distinct from (to_jsonb(old) - v_libres) then
    perform _periodo_abierto(old.fecha);
    perform _periodo_abierto(new.fecha);
  end if;
  return new;
end $$;

drop trigger if exists pagos_zz_periodo on public.pagos;
create trigger pagos_zz_periodo before insert or update or delete on public.pagos
  for each row execute function public._periodo_doc_controlar('comprobante_url', 'nota');
drop trigger if exists cobros_zz_periodo on public.cobros;
create trigger cobros_zz_periodo before insert or update or delete on public.cobros
  for each row execute function public._periodo_doc_controlar();
drop trigger if exists movimientos_cuentas_zz_periodo on public.movimientos_cuentas;
create trigger movimientos_cuentas_zz_periodo before insert or update or delete on public.movimientos_cuentas
  for each row execute function public._periodo_doc_controlar();
drop trigger if exists ajustes_saldo_zz_periodo on public.ajustes_saldo;
create trigger ajustes_saldo_zz_periodo before insert or update or delete on public.ajustes_saldo
  for each row execute function public._periodo_doc_controlar();

-- Cheques: las fechas de débito, depósito y rechazo (cheques_marcar).
create or replace function public._cheques_periodo_controlar()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.debito_fecha is distinct from old.debito_fecha then
    perform _periodo_abierto(old.debito_fecha);
    perform _periodo_abierto(new.debito_fecha);
  end if;
  if new.deposito_fecha is distinct from old.deposito_fecha then
    perform _periodo_abierto(old.deposito_fecha);
    perform _periodo_abierto(new.deposito_fecha);
  end if;
  if new.rechazo_fecha is distinct from old.rechazo_fecha then
    perform _periodo_abierto(old.rechazo_fecha);
    perform _periodo_abierto(new.rechazo_fecha);
  end if;
  return new;
end $$;

drop trigger if exists cheques_zz_periodo on public.cheques;
create trigger cheques_zz_periodo before update on public.cheques
  for each row execute function public._cheques_periodo_controlar();

-- ---------------------------------------------------------------------------
-- Cerrar y reabrir
-- ---------------------------------------------------------------------------

-- Los meses para la pantalla: los últimos 12 (hasta el actual) y cualquier
-- otro que tenga fila, con lo que queda por revisar en cada uno.
create or replace function public.periodos_listar()
returns table (periodo text, estado text, cerrado_por_nombre text, cerrado_en timestamptz,
               reabierto_por_nombre text, reabierto_en timestamptz, motivo text,
               en_espera integer, cambios_fudo integer, sin_cuenta integer, gastos integer)
language plpgsql stable security definer set search_path = public as $$
declare
  v_hoy date := _hoy_ar();
begin
  if not (_puede_cerrar_mes() or es_admin()) then
    raise exception 'No tenés permiso para ver los meses cerrados.';
  end if;
  return query
  with meses as (
    select to_char(m, 'YYYY-MM') as periodo
    from generate_series(date_trunc('month', v_hoy) - interval '11 months', date_trunc('month', v_hoy), interval '1 month') m
    union
    select p.periodo from periodos p
  )
  select m.periodo,
         coalesce(p.estado, 'abierto'),
         pc.nombre, p.cerrado_en, pr.nombre, p.reabierto_en, p.motivo,
         (select count(*)::int from gastos g
           where g.en_espera and g.estado <> 'Anulado' and to_char(g.fecha, 'YYYY-MM') = m.periodo),
         (select count(*)::int from gastos g
           where not g.en_espera and g.fudo_espera is not null and _gasto_periodo(g.periodo, g.fecha) = m.periodo),
         (select count(*)::int from gastos g
           where not g.en_espera and g.estado <> 'Anulado' and g.cuenta is null and _gasto_periodo(g.periodo, g.fecha) = m.periodo),
         (select count(*)::int from gastos g
           where not g.en_espera and g.estado <> 'Anulado' and _gasto_periodo(g.periodo, g.fecha) = m.periodo)
  from meses m
  left join periodos p on p.periodo = m.periodo
  left join profiles pc on pc.id = p.cerrado_por
  left join profiles pr on pr.id = p.reabierto_por
  order by m.periodo desc;
end $$;

create or replace function public.periodos_cerrar(p_periodo text)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_per    text := btrim(coalesce(p_periodo, ''));
  v_espera integer;
begin
  if not _puede_cerrar_mes() then
    raise exception 'No tenés permiso para cerrar meses.';
  end if;
  if v_per !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'El mes viene mal armado. Recargá la página.';
  end if;
  if v_per > to_char(_hoy_ar(), 'YYYY-MM') then
    raise exception 'No se puede cerrar un mes que todavía no empezó.';
  end if;
  perform pg_advisory_xact_lock(hashtext('periodos:' || v_per));
  if _periodo_cerrado(v_per) then
    raise exception 'El mes % ya está cerrado. Recargá la página.', v_per;
  end if;

  insert into periodos (periodo, estado, cerrado_por, cerrado_en, updated_at)
  values (v_per, 'cerrado', auth.uid(), now(), now())
  on conflict (periodo) do update
    set estado = 'cerrado', cerrado_por = excluded.cerrado_por, cerrado_en = excluded.cerrado_en, updated_at = now();

  select count(*) into v_espera from gastos
  where en_espera and estado <> 'Anulado' and to_char(fecha, 'YYYY-MM') = v_per;
  return jsonb_build_object('periodo', v_per, 'en_espera', v_espera);
end $$;

create or replace function public.periodos_reabrir(p_periodo text, p_motivo text)
returns void language plpgsql volatile security definer set search_path = public as $$
declare
  v_per    text := btrim(coalesce(p_periodo, ''));
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
begin
  if not _puede_cerrar_mes() then
    raise exception 'No tenés permiso para reabrir meses.';
  end if;
  if v_motivo is null then
    raise exception 'Contá por qué se reabre el mes: queda en el historial.';
  end if;
  perform pg_advisory_xact_lock(hashtext('periodos:' || v_per));
  if not _periodo_cerrado(v_per) then
    raise exception 'El mes % no está cerrado. Recargá la página.', v_per;
  end if;
  perform _motivo(v_motivo);
  update periodos
    set estado = 'abierto', reabierto_por = auth.uid(), reabierto_en = now(), motivo = v_motivo, updated_at = now()
    where periodo = v_per;
  perform _motivo(null);
end $$;

revoke execute on function public.periodos_listar() from anon, public;
revoke execute on function public.periodos_cerrar(text) from anon, public;
revoke execute on function public.periodos_reabrir(text, text) from anon, public;
grant execute on function public.periodos_listar() to authenticated;
grant execute on function public.periodos_cerrar(text) to authenticated;
grant execute on function public.periodos_reabrir(text, text) to authenticated;
revoke execute on function public._puede_cerrar_mes() from anon, public;
grant execute on function public._puede_cerrar_mes() to authenticated;

-- ---------------------------------------------------------------------------
-- FUDO: pagos con meses cerrados y gastos en espera
-- ---------------------------------------------------------------------------

-- La fecha con que se guarda un pago de Fudo: la suya si su mes está abierto;
-- si está cerrado, el primer día del período del gasto (cuando es posterior y
-- está abierto); si no, null = queda pendiente.
create or replace function public._fudo_pago_fecha(p_fecha date, p_inicio_periodo date)
returns date language sql stable security definer set search_path = public as $$
  select case
    when not _periodo_cerrado(p_fecha) then p_fecha
    when p_inicio_periodo > p_fecha and not _periodo_cerrado(p_inicio_periodo) then p_inicio_periodo
  end;
$$;

-- Los pagos de Fudo de un gasto (sin pagos de la app): crea los que faltan,
-- corrige fechas y anula los que ya no vienen, sin tocar meses cerrados.
-- Devuelve {pagos: cuántos cambió, pendiente: si algo quedó sin aplicar}.
create or replace function public._gastos_fudo_pagos(p_gasto uuid, p_item jsonb, p_cuenta uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_g      gastos%rowtype;
  v_pago   jsonb;
  v_ids    text[] := '{}';
  v_fecha  date;
  v_inicio date;
  v_n      int := 0;
  v_pend   boolean := false;
begin
  select * into v_g from gastos where id = p_gasto;
  v_inicio := (_gasto_periodo(v_g.periodo, v_g.fecha) || '-01')::date;

  for v_pago in select * from jsonb_array_elements(coalesce(p_item->'pagos', '[]'::jsonb)) loop
    continue when nullif(v_pago->>'id', '') is null or coalesce((v_pago->>'monto')::numeric, 0) <= 0;
    v_ids := v_ids || (v_pago->>'id');
    v_fecha := _fudo_pago_fecha(coalesce((v_pago->>'fecha')::date, v_g.fecha), v_inicio);
    if not exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id
                   where a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null) then
      if v_fecha is null then
        v_pend := true;
        continue;
      end if;
      perform _pago_crear(v_fecha, v_g.proveedor_id, coalesce(nullif(v_pago->>'forma', ''), 'Fudo'), p_cuenta,
              round((v_pago->>'monto')::numeric, 2), null, 'fudo', v_pago->>'id', v_g.id, round((v_pago->>'monto')::numeric, 2));
      v_n := v_n + 1;
    elsif v_fecha is not null then
      -- Corrige la fecha si cambió (A1), solo entre meses abiertos.
      update pagos p
        set fecha = v_fecha
        from gastos_pagos a
        where a.pago_id = p.id and a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null
          and p.fecha is distinct from v_fecha and not _periodo_cerrado(p.fecha);
      if found then
        v_n := v_n + 1;
      end if;
    end if;
  end loop;

  if exists (select 1 from pagos p join gastos_pagos a on a.pago_id = p.id
             where a.gasto_id = v_g.id and p.origen = 'fudo' and p.anulado_en is null
               and not (p.fudo_payment_id = any(v_ids)) and _periodo_cerrado(p.fecha)) then
    v_pend := true;
  end if;
  update pagos p
    set anulado_en = now(), anulado_motivo = 'Ya no figura en Fudo.'
    from gastos_pagos a
    where a.pago_id = p.id and a.gasto_id = v_g.id and p.origen = 'fudo' and p.anulado_en is null
      and not (p.fudo_payment_id = any(v_ids)) and not _periodo_cerrado(p.fecha);
  return jsonb_build_object('pagos', v_n, 'pendiente', v_pend);
end $$;
revoke execute on function public._gastos_fudo_pagos(uuid, jsonb, uuid) from anon, authenticated, public;

create or replace function public.gastos_fudo_aplicar(p_local text DEFAULT NULL::text, p_items jsonb DEFAULT '[]'::jsonb, p_completo boolean DEFAULT false, p_origen text DEFAULT 'boton'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caja      text;
  v_cuenta    uuid;
  v_it        jsonb;
  v_g         gastos%rowtype;
  v_ids       text[] := '{}';
  v_app       int;
  v_pagado    numeric;
  v_monto     numeric;
  v_fecha     date;
  v_cancelado boolean;
  v_espera    boolean;
  v_difiere   boolean;
  v_pagos_res jsonb;
  v_nuevos    int := 0;
  v_cambiados int := 0;
  v_pagos     int := 0;
  v_anulados  int := 0;
  v_revisar   int := 0;
  v_en_espera int := 0;
  v_res       jsonb;
begin
  if not _gastos_fudo_puede() then
    raise exception 'Solo un administrador puede sincronizar Fudo.';
  end if;
  select caja_default into v_caja from locales_config where sucursal = p_local and tiene_fudo;
  if not found then
    raise exception 'El local % no tiene Fudo.', coalesce(p_local, '(vacío)');
  end if;
  if jsonb_typeof(p_items) is distinct from 'array' then
    raise exception 'Los gastos de Fudo tienen que venir en una lista.';
  end if;
  v_cuenta := _cuenta_por_nombre(v_caja);

  -- Una sincronización por sucursal a la vez.
  perform pg_advisory_xact_lock(hashtext('gastos_fudo:' || p_local));

  for v_it in select * from jsonb_array_elements(p_items) loop
    continue when nullif(v_it->>'fudo_id', '') is null;
    v_ids := v_ids || (v_it->>'fudo_id');
    v_monto := round(coalesce((v_it->>'monto')::numeric, 0), 2);
    v_fecha := coalesce((v_it->>'fecha')::date, current_date);
    v_cancelado := coalesce((v_it->>'cancelado')::boolean, false);

    select * into v_g from gastos where local = p_local and fudo_id = v_it->>'fudo_id' for update;

    if not found then
      -- Uno cancelado que la app nunca vio no se trae.
      continue when v_cancelado or v_monto <= 0;
      -- G9: de un mes cerrado entra en espera (no suma) y sus pagos esperan con él.
      v_espera := _periodo_cerrado(v_fecha);
      insert into gastos (fecha, local, monto, forma_pago, estado, origen, fudo_id, fudo_descripcion, fudo_categoria,
                          fudo_proveedor, fudo_estado, fudo_sincronizado_en, fecha_vencimiento, en_espera, fudo_espera)
      values (v_fecha, p_local, v_monto, coalesce(nullif(v_it->>'forma', ''), 'Cta. Cte.'), 'Pendiente de pago', 'fudo',
              v_it->>'fudo_id', nullif(btrim(v_it->>'descripcion'), ''), nullif(btrim(v_it->>'categoria'), ''),
              nullif(btrim(v_it->>'proveedor'), ''), v_it->>'estado', now(), (v_it->>'vencimiento')::date,
              v_espera, case when v_espera then v_it end)
      returning * into v_g;
      v_nuevos := v_nuevos + 1;
      if v_espera then
        v_en_espera := v_en_espera + 1;
        continue;
      end if;

    elsif v_g.en_espera then
      -- G9: todavía no se eligió el mes. Se actualiza con lo que dice Fudo (no
      -- suma en ningún lado); si su mes ya está abierto, sale de espera solo.
      if v_cancelado then
        update gastos set estado = 'Anulado', fudo_estado = v_it->>'estado', fudo_sincronizado_en = now(), fudo_espera = null
          where id = v_g.id and estado <> 'Anulado';
        if found then v_anulados := v_anulados + 1; end if;
        continue;
      end if;
      v_espera := _periodo_cerrado(_gasto_periodo(v_g.periodo, v_fecha));
      update gastos
        set monto = case when v_monto > 0 then v_monto else monto end,
            fecha = v_fecha,
            estado = case when estado = 'Anulado' then 'Pendiente de pago' else estado end,
            fudo_descripcion = nullif(btrim(v_it->>'descripcion'), ''),
            fudo_categoria = nullif(btrim(v_it->>'categoria'), ''),
            fudo_proveedor = nullif(btrim(v_it->>'proveedor'), ''),
            fudo_estado = v_it->>'estado',
            fudo_sincronizado_en = now(),
            fecha_vencimiento = coalesce(fecha_vencimiento, (v_it->>'vencimiento')::date),
            en_espera = v_espera,
            fudo_espera = case when v_espera then v_it end
        where id = v_g.id
        returning * into v_g;
      if v_espera then
        v_en_espera := v_en_espera + 1;
        continue;
      end if;
      v_cambiados := v_cambiados + 1;

    elsif _periodo_cerrado(_gasto_periodo(v_g.periodo, v_g.fecha))
          or _periodo_cerrado(_gasto_periodo(v_g.periodo, v_fecha)) then
      -- G9: gasto de un mes cerrado. No se cambia: lo distinto queda en
      -- fudo_espera y se aplica cuando el mes se reabre.
      v_difiere := (v_monto > 0 and v_g.monto is distinct from v_monto)
                   or (v_g.periodo is null and v_g.fecha is distinct from v_fecha)
                   or v_g.fudo_descripcion is distinct from nullif(btrim(v_it->>'descripcion'), '')
                   or v_g.fudo_categoria is distinct from nullif(btrim(v_it->>'categoria'), '')
                   or v_g.fudo_proveedor is distinct from nullif(btrim(v_it->>'proveedor'), '')
                   or (v_cancelado and v_g.estado <> 'Anulado')
                   or (not v_cancelado and v_g.estado = 'Anulado' and v_g.anulado_en is null);
      update gastos set fudo_sincronizado_en = now(), fudo_espera = case when v_difiere then v_it end
        where id = v_g.id
        returning * into v_g;
      if v_difiere then v_en_espera := v_en_espera + 1; end if;
      continue when v_cancelado or v_g.estado = 'Anulado';
      -- Los pagos sí: se pueden registrar con fecha de un mes abierto.
      select count(*) into v_app from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app';
      if v_app = 0 then
        v_pagos_res := _gastos_fudo_pagos(v_g.id, v_it, v_cuenta);
        v_pagos := v_pagos + (v_pagos_res->>'pagos')::int;
        if (v_pagos_res->>'pendiente')::boolean and not v_difiere then
          update gastos set fudo_espera = v_it where id = v_g.id;
          v_en_espera := v_en_espera + 1;
        end if;
      end if;
      perform gastos_recalcular_estado(v_g.id);
      continue;

    else
      if v_g.monto is distinct from v_monto
         or v_g.fecha is distinct from v_fecha
         or v_g.fudo_descripcion is distinct from nullif(btrim(v_it->>'descripcion'), '')
         or v_g.fudo_categoria is distinct from nullif(btrim(v_it->>'categoria'), '')
         or v_g.fudo_proveedor is distinct from nullif(btrim(v_it->>'proveedor'), '')
         or v_g.fudo_estado is distinct from v_it->>'estado' then
        v_cambiados := v_cambiados + 1;
      end if;
      update gastos
        set monto = case when v_monto > 0 then v_monto else monto end,
            -- G9: si se eligió otro mes (gasto que estuvo en espera), la fecha queda la del mes elegido.
            fecha = case when periodo is not null and periodo <> to_char(v_fecha, 'YYYY-MM') then fecha else v_fecha end,
            fudo_descripcion = nullif(btrim(v_it->>'descripcion'), ''),
            fudo_categoria = nullif(btrim(v_it->>'categoria'), ''),
            fudo_proveedor = nullif(btrim(v_it->>'proveedor'), ''),
            fudo_estado = v_it->>'estado',
            fudo_sincronizado_en = now(),
            fudo_espera = null,
            -- El vencimiento de Fudo entra solo si en la app no se cargó uno.
            fecha_vencimiento = coalesce(fecha_vencimiento, (v_it->>'vencimiento')::date)
        where id = v_g.id
        returning * into v_g;
    end if;

    select count(*) into v_app from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app';

    if v_cancelado then
      if v_app = 0 then
        if v_g.estado <> 'Anulado' then
          update gastos set estado = 'Anulado', fudo_revisar = false where id = v_g.id;
          v_anulados := v_anulados + 1;
        end if;
      elsif not v_g.fudo_revisar then
        update gastos set fudo_revisar = true where id = v_g.id;
        v_revisar := v_revisar + 1;
      end if;
      continue;
    end if;

    -- Lo descancelaron en Fudo: vuelve a contar.
    if v_g.estado = 'Anulado' then
      update gastos set estado = 'Pendiente de pago' where id = v_g.id;
    end if;

    if v_app = 0 then
      -- Los pagos de Fudo que faltan, y se anulan los que ya no vienen.
      v_pagos_res := _gastos_fudo_pagos(v_g.id, v_it, v_cuenta);
      v_pagos := v_pagos + (v_pagos_res->>'pagos')::int;
      if (v_pagos_res->>'pendiente')::boolean then
        update gastos set fudo_espera = v_it where id = v_g.id;
        v_en_espera := v_en_espera + 1;
      end if;
      if v_g.fudo_revisar then
        update gastos set fudo_revisar = false where id = v_g.id;
      end if;
    else
      -- Pagado en la app: si Fudo bajó el monto por debajo de lo pagado, avisar.
      v_pagado := _gasto_pagado(v_g.id);
      if v_pagado > v_g.monto and not v_g.fudo_revisar then
        update gastos set fudo_revisar = true where id = v_g.id;
        v_revisar := v_revisar + 1;
      end if;
    end if;

    perform gastos_recalcular_estado(v_g.id);
  end loop;

  -- Los que ya no vienen de Fudo (solo si se leyó todo).
  if p_completo then
    for v_g in
      select * from gastos
      where local = p_local and origen = 'fudo' and estado <> 'Anulado' and not (fudo_id = any(v_ids))
      for update
    loop
      if v_g.en_espera then
        update gastos set estado = 'Anulado', fudo_estado = 'NO_FIGURA', fudo_espera = null where id = v_g.id;
        v_anulados := v_anulados + 1;
      elsif _periodo_cerrado(_gasto_periodo(v_g.periodo, v_g.fecha)) then
        -- G9: de un mes cerrado: queda pendiente hasta que se reabra.
        if v_g.fudo_espera is null then
          update gastos set fudo_espera = jsonb_build_object('fudo_id', v_g.fudo_id, 'no_figura', true) where id = v_g.id;
          v_en_espera := v_en_espera + 1;
        end if;
      elsif exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app') then
        if not v_g.fudo_revisar then
          update gastos set fudo_revisar = true, fudo_estado = 'NO_FIGURA' where id = v_g.id;
          v_revisar := v_revisar + 1;
        end if;
      else
        update gastos set estado = 'Anulado', fudo_estado = 'NO_FIGURA', fudo_espera = null where id = v_g.id;
        v_anulados := v_anulados + 1;
      end if;
    end loop;
  end if;

  v_res := jsonb_build_object('leidos', jsonb_array_length(p_items), 'nuevos', v_nuevos, 'cambiados', v_cambiados,
                              'pagos', v_pagos, 'anulados', v_anulados, 'revisar', v_revisar, 'en_espera', v_en_espera,
                              'completo', p_completo);
  insert into gastos_fudo_sync (local, origen, ok, resumen, ejecutado_por)
  values (p_local, coalesce(p_origen, 'boton'), true, v_res, auth.uid());
  return v_res;
end;
$function$;

-- Ceci elige el mes de un gasto de Fudo en espera: el mismo (reabriéndolo
-- antes) o uno abierto. Si es otro mes, la fecha pasa al día 1 de ese mes y la
-- de Fudo queda en las observaciones. Ahí se crean sus pagos.
create or replace function public.gastos_espera_resolver(p_id uuid, p_periodo text)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_g     gastos%rowtype;
  v_per   text := nullif(btrim(coalesce(p_periodo, '')), '');
  v_item  jsonb;
  v_caja  text;
  v_res   jsonb;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede cargar gastos.';
  end if;
  if v_per is null or v_per !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'Elegí el mes al que va el gasto.';
  end if;
  select * into v_g from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Recargá la página.';
  end if;
  if not v_g.en_espera or v_g.estado = 'Anulado' then
    raise exception 'Este gasto ya no está en espera. Recargá la página.';
  end if;
  perform _periodo_abierto(v_per);
  if v_per > to_char(_hoy_ar(), 'YYYY-MM') then
    raise exception 'Elegí un mes que ya empezó.';
  end if;

  v_item := v_g.fudo_espera;
  perform _motivo('Gasto de Fudo en espera: va a ' || v_per || '.');
  update gastos
    set periodo = v_per,
        fecha = case when to_char(fecha, 'YYYY-MM') = v_per then fecha else (v_per || '-01')::date end,
        observaciones = case when to_char(fecha, 'YYYY-MM') = v_per then observaciones
                             else concat_ws(E'\n', nullif(btrim(observaciones), ''),
                                            'Fecha en Fudo: ' || to_char(fecha, 'DD/MM/YYYY') || ' (ese mes estaba cerrado).') end,
        en_espera = false,
        fudo_espera = null
    where id = p_id
    returning * into v_g;

  select caja_default into v_caja from locales_config where sucursal = v_g.local;
  v_res := _gastos_fudo_pagos(p_id, coalesce(v_item, '{}'::jsonb), _cuenta_por_nombre(v_caja));
  if (v_res->>'pendiente')::boolean then
    update gastos set fudo_espera = v_item where id = p_id;
  end if;
  perform gastos_recalcular_estado(p_id);
  perform _motivo(null);
  return v_res || jsonb_build_object('periodo', v_per);
end $$;
revoke execute on function public.gastos_espera_resolver(uuid, text) from anon, public;
grant execute on function public.gastos_espera_resolver(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- Lo que no suma: v_gastos deja afuera los gastos en espera. v_gastos_todos
-- los incluye (para el filtro «En espera» y para abrir uno por link).
-- ---------------------------------------------------------------------------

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
    ((
        CASE
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END)::numeric * COALESCE(pg.pagado, (0)::numeric)) AS pagado,
    GREATEST((g.monto - ((
        CASE
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END)::numeric * COALESCE(pg.pagado, (0)::numeric))), (0)::numeric) AS saldo,
    COALESCE(pg.pagos, (0)::bigint) AS pagos,
    COALESCE(adj.adjuntos, (0)::bigint) AS adjuntos,
    ((g.estado = ANY (ARRAY['Pendiente de pago'::text, 'Parcial'::text])) AND (g.fecha_vencimiento < CURRENT_DATE) AND (g.comprobante_tipo IS DISTINCT FROM 'NC'::text)) AS vencido,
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
            WHEN (g.comprobante_tipo = 'NC'::text) THEN '-1'::integer
            ELSE 1
        END AS signo,
    COALESCE(co.costo, (0)::numeric) AS costo,
    COALESCE(rep.reparto, '[]'::jsonb) AS reparto,
    COALESCE(ven.vencimientos, '[]'::jsonb) AS vencimientos,
    g.fudo_espera
   FROM (((((((((((((gastos g
     LEFT JOIN plan_cuentas cu ON ((cu.codigo = g.cuenta)))
     LEFT JOIN proveedores pr ON ((pr.id = g.proveedor_id)))
     LEFT JOIN profiles pc ON ((pc.id = g.created_by)))
     LEFT JOIN profiles pa ON ((pa.id = g.anulado_por)))
     LEFT JOIN compras_facturas f ON ((f.gasto_id = g.id)))
     LEFT JOIN compras_pedidos ped ON ((ped.id = f.pedido_id)))
     LEFT JOIN LATERAL ( SELECT sum(a.monto) AS pagado,
            count(*) AS pagos
           FROM (gastos_pagos a
             JOIN pagos p ON ((p.id = a.pago_id)))
          WHERE ((a.gasto_id = g.id) AND (p.anulado_en IS NULL))) pg ON (true))
     LEFT JOIN LATERAL ( SELECT p.fecha,
            c.nombre AS caja,
            p.comprobante_url,
            p.forma_pago,
            p.registrado_por
           FROM ((gastos_pagos a
             JOIN pagos p ON ((p.id = a.pago_id)))
             LEFT JOIN cajas c ON ((c.id = p.cuenta_id)))
          WHERE ((a.gasto_id = g.id) AND (p.anulado_en IS NULL))
          ORDER BY p.fecha DESC, p.created_at DESC
         LIMIT 1) up ON (true))
     LEFT JOIN profiles pp ON ((pp.id = up.registrado_por)))
     LEFT JOIN LATERAL ( SELECT count(*) AS adjuntos
           FROM gastos_adjuntos a
          WHERE (a.gasto_id = g.id)) adj ON (true))
     LEFT JOIN LATERAL ( SELECT sum(c.costo) AS costo
           FROM v_gastos_costo_unidad c
          WHERE (c.gasto_id = g.id)) co ON (true))
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) ORDER BY r.unidad) AS reparto
           FROM gastos_reparto r
          WHERE (r.gasto_id = g.id)) rep ON (true))
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) ORDER BY v.nro) AS vencimientos
           FROM gastos_vencimientos v
          WHERE (v.gasto_id = g.id)) ven ON (true))
  WHERE es_admin();

revoke all on public.v_gastos_todos from anon;
grant select on public.v_gastos_todos to authenticated;
comment on view public.v_gastos_todos is 'G9: v_gastos con los gastos en espera (filtro «En espera» y link a un gasto).';

create or replace view public.v_gastos as
  select * from public.v_gastos_todos where not en_espera;

CREATE OR REPLACE FUNCTION public.gastos_listar(p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_estado text DEFAULT 'todos'::text, p_local text DEFAULT NULL::text, p_q text DEFAULT NULL::text, p_origen text DEFAULT NULL::text, p_orden text DEFAULT 'nuevos'::text, p_cuenta text DEFAULT NULL::text)
 RETURNS SETOF v_gastos
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select v.*
  from v_gastos_todos v
  where case when p_estado = 'espera' then (v.en_espera and v.estado <> 'Anulado') or v.fudo_espera is not null
             else not v.en_espera end
    and (p_estado = 'espera' or p_desde is null or v.fecha >= p_desde)
    and (p_estado = 'espera' or p_hasta is null or v.fecha <= p_hasta)
    and case coalesce(p_estado, 'todos')
          when 'pendientes' then v.estado in ('Pendiente de pago', 'Parcial')
          when 'pagados' then v.estado = 'Pagado'
          when 'anulados' then v.estado = 'Anulado'
          else true
        end
    and (nullif(btrim(p_local), '') is null or v.local = btrim(p_local)
         or exists (select 1 from jsonb_array_elements(v.reparto) r where r->>'unidad' = btrim(p_local)))
    and (nullif(btrim(p_origen), '') is null or v.origen = btrim(p_origen))
    and case coalesce(nullif(btrim(p_cuenta), ''), '')
          when '' then true
          when 'sin' then v.cuenta is null
          when 'otros' then v.uso_gastos = 'otro_pago'
          else v.cuenta = btrim(p_cuenta) or v.cuenta like btrim(p_cuenta) || '.%'
        end
    and (
      nullif(btrim(p_q), '') is null
      or strpos(
        _gastos_norm(concat_ws(' ', v.proveedor_nombre, v.cuenta_nombre, v.categoria, v.rubro, v.local, v.observaciones,
                               v.factura_numero, v.fudo_descripcion, v.fudo_categoria, v.fudo_proveedor,
                               v.comprobante_numero, regexp_replace(coalesce(v.comprobante_numero, ''), '\D', '', 'g'),
                               case when v.factura_pedido_numero is not null
                                    then 'P-' || lpad(v.factura_pedido_numero::text, 4, '0') end)),
        _gastos_norm(btrim(p_q))
      ) > 0
    )
  order by
    case when p_orden = 'viejos' then v.fecha end asc,
    case when p_orden is distinct from 'viejos' then v.fecha end desc,
    v.created_at desc,
    v.id desc;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_resumen(p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_estado text DEFAULT 'todos'::text, p_local text DEFAULT NULL::text, p_q text DEFAULT NULL::text, p_origen text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with periodo as (
    select monto, costo, signo, uso_gastos, cuenta, origen from v_gastos
    where estado <> 'Anulado' and (p_desde is null or fecha >= p_desde) and (p_hasta is null or fecha <= p_hasta)
  )
  select jsonb_build_object(
    'espera_count', (select count(*) from v_gastos_todos where (en_espera and estado <> 'Anulado') or fudo_espera is not null),
    'pendiente', coalesce((select sum(signo * saldo) from v_gastos where estado in ('Pendiente de pago', 'Parcial')), 0),
    -- Cuántos falta pagar: una NC no se paga (el monto pendiente sí la resta).
    'pendientes_count', (select count(*) from v_gastos where estado in ('Pendiente de pago', 'Parcial') and signo = 1),
    'pagado_periodo', coalesce((
      select sum(a.monto)
      from gastos_pagos a
      join pagos p on p.id = a.pago_id
      join v_gastos g on g.id = a.gasto_id
      where p.anulado_en is null and g.estado <> 'Anulado'
        and (p_desde is null or p.fecha >= p_desde) and (p_hasta is null or p.fecha <= p_hasta)
    ), 0),
    'total_periodo', coalesce((select sum(costo) from periodo where uso_gastos is distinct from 'otro_pago'), 0),
    'gastos_periodo', (select count(*) from periodo where uso_gastos is distinct from 'otro_pago'),
    'otros_periodo', coalesce((select sum(signo * monto) from periodo where uso_gastos = 'otro_pago'), 0),
    'otros_count', (select count(*) from periodo where uso_gastos = 'otro_pago'),
    'sin_clasificar_count', (select count(*) from periodo where cuenta is null),
    'filtrado_total', coalesce((select sum(signo * monto) from gastos_listar(p_desde, p_hasta, p_estado, p_local, p_q, p_origen, 'nuevos', p_cuenta) where estado <> 'Anulado'), 0)
  );
$function$;

CREATE OR REPLACE FUNCTION public.gastos_agenda()
 RETURNS TABLE(gasto_id uuid, nro integer, vence date, importe numeric, saldo_gasto numeric, es_nc boolean, vencido boolean, fecha date, local text, proveedor_id uuid, proveedor text, titulo text, comprobante text, forma_pago text, origen text, estado text, debito_cuenta_id uuid, debito_cuenta text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hoy date := _hoy_ar();
begin
  if not _puede_pagar() then
    raise exception 'No tenés permiso para ver la agenda de pagos.';
  end if;
  return query
  select g.id, v.nro, v.fecha, (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * v.saldo,
         (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * (g.monto - _gasto_pagado(g.id)),
         coalesce(g.comprobante_tipo = 'NC', false),
         g.comprobante_tipo is distinct from 'NC' and v.fecha < v_hoy,
         g.fecha, g.local, g.proveedor_id,
         coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'Sin proveedor'),
         coalesce(cu.nombre, nullif(g.fudo_descripcion, ''), g.observaciones, g.categoria),
         nullif(concat_ws(' ', case g.comprobante_tipo when 'NC' then 'NC' when 'A' then 'Fact. A' when 'B' then 'Fact. B'
                                     when 'C' then 'Fact. C' when 'ticket' then 'Ticket' end, g.comprobante_numero), ''),
         g.forma_pago, g.origen, g.estado,
         case when fp.tipo = 'debito_automatico' then rc.cuenta_debito_id end,
         case when fp.tipo = 'debito_automatico' then cd.nombre end
  from gastos g
  cross join lateral gastos_vencimientos_saldo(g.id) v
  left join proveedores pr on pr.id = g.proveedor_id
  left join plan_cuentas cu on cu.codigo = g.cuenta
  left join gastos_recurrentes rc on rc.id = g.recurrente_id
  -- El débito sale de la forma del gasto que se repite (el gasto del mes pudo generarse antes de cambiarla).
  left join formas_pago fp on fp.nombre = coalesce(rc.forma_pago, g.forma_pago)
  left join cajas cd on cd.id = rc.cuenta_debito_id
  where g.estado in ('Pendiente de pago', 'Parcial') and v.saldo > 0 and not g.en_espera
  order by v.fecha, g.fecha, g.id, v.nro;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_generar_recurrentes(p_hasta date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hasta  date := coalesce(p_hasta, (now() at time zone 'America/Argentina/Buenos_Aires')::date);
  v_r      gastos_recurrentes%rowtype;
  v_mes    date;
  v_fecha  date;
  v_monto  numeric;
  v_n      int := 0;
begin
  if not _gastos_puede_sistema() then
    raise exception 'Solo un administrador puede generar los gastos que se repiten.';
  end if;
  -- Dos aperturas a la vez no generan dos veces (además del índice único).
  perform pg_advisory_xact_lock(hashtext('gastos_recurrentes'));

  for v_r in select * from gastos_recurrentes where activo loop
    v_mes := greatest(date_trunc('month', v_r.desde)::date, (date_trunc('month', v_hasta) - interval '11 months')::date);
    while v_mes <= v_hasta loop
      v_fecha := _gastos_dia_del_periodo(v_mes, v_r.dia_del_mes);
      exit when v_fecha > v_hasta or (v_r.hasta is not null and v_fecha > v_r.hasta);
      if v_fecha >= v_r.desde
         and not _periodo_cerrado(to_char(v_mes, 'YYYY-MM'))
         and not exists (select 1 from gastos where recurrente_id = v_r.id and periodo = to_char(v_mes, 'YYYY-MM')) then
        -- Monto variable: el del último que se generó (ya corregido, si lo corrigieron).
        v_monto := v_r.monto;
        if v_r.monto_variable then
          select g.monto into v_monto from gastos g
          where g.recurrente_id = v_r.id order by g.periodo desc limit 1;
          v_monto := coalesce(v_monto, v_r.monto);
        end if;
        insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, observaciones,
                            created_by, origen, recurrente_id, periodo, a_confirmar, fecha_vencimiento)
        values (v_fecha, v_r.local, v_r.cuenta, v_r.proveedor_id, v_monto, v_r.forma_pago,
                'Pendiente de pago', concat_ws(E'\n', v_r.nombre, nullif(btrim(v_r.observaciones), '')),
                v_r.creado_por, 'recurrente', v_r.id, to_char(v_mes, 'YYYY-MM'), v_r.monto_variable,
                case when v_r.dias_para_vencer is not null then v_fecha + v_r.dias_para_vencer end)
        on conflict do nothing;
        if found then v_n := v_n + 1; end if;
      end if;
      v_mes := (v_mes + interval '1 month')::date;
    end loop;
  end loop;
  return jsonb_build_object('generados', v_n);
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_fudo_equivalencia_guardar(p_texto text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_etiqueta text := _gastos_fudo_etiqueta(p_texto, null);
  v_cuenta   text := nullif(btrim(p_cuenta), '');
  v_n        integer;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede clasificar los gastos de Fudo.';
  end if;
  if v_etiqueta is null then
    raise exception 'Falta lo que dice Fudo.';
  end if;
  perform set_config('gastos.por_equivalencia', 'on', true);

  if v_cuenta is null then
    delete from gastos_fudo_equivalencias where etiqueta = v_etiqueta;
    update gastos set cuenta = null
      where origen = 'fudo' and cuenta_automatica
        and _gastos_fudo_etiqueta(fudo_categoria, fudo_proveedor) = v_etiqueta
        and (en_espera or not _periodo_cerrado(_gasto_periodo(periodo, fecha)));
    get diagnostics v_n = row_count;
  else
    if not _gastos_cuenta_valida(v_cuenta) then
      raise exception 'La cuenta % no se usa en Gastos. Elegí otra.', v_cuenta;
    end if;
    insert into gastos_fudo_equivalencias (etiqueta, texto, cuenta, actualizado_por)
    values (v_etiqueta, btrim(p_texto), v_cuenta, auth.uid())
    on conflict (etiqueta) do update
      set cuenta = excluded.cuenta, actualizado_por = excluded.actualizado_por, updated_at = now();
    update gastos set cuenta = v_cuenta
      where origen = 'fudo' and (cuenta is null or cuenta_automatica) and cuenta is distinct from v_cuenta
        and _gastos_fudo_etiqueta(fudo_categoria, fudo_proveedor) = v_etiqueta
        and (en_espera or not _periodo_cerrado(_gasto_periodo(periodo, fecha)));
    get diagnostics v_n = row_count;
  end if;

  perform set_config('gastos.por_equivalencia', '', true);
  return v_n;
end;
$function$;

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
  if not exists (select 1 from locales_config where sucursal = p_local and tiene_fudo) then
    raise exception '% no usa Fudo.', p_local;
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

-- Tesorería › Cuentas: «Entendido» en el aviso de cobros de un mes cerrado.
create or replace function public.fudo_cobros_aviso_visto(p_ids uuid[])
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para gestionar la tesorería.';
  end if;
  update fudo_cobros_sync set aviso_visto_en = now(), aviso_visto_por = auth.uid()
    where id = any(coalesce(p_ids, '{}')) and meses_cerrados is not null and aviso_visto_en is null;
end $$;
revoke execute on function public.fudo_cobros_aviso_visto(uuid[]) from anon, public;
grant execute on function public.fudo_cobros_aviso_visto(uuid[]) to authenticated;
