-- ============================================================================
-- Gastos G4 (2026-12-10): cuentas con saldo, movimientos y ajustes. Épica Gastos y pagos.
--
-- - cajas (en pantalla «Cuentas»): tipo, unidad, razón social, banco, alias o CBU
--   y saldo inicial con fecha. Las actuales pasan a efectivo con la unidad que
--   dice locales_config.caja_default.
-- - formas_pago.tipo: qué datos pide la forma y si mueve una cuenta. Se suman
--   «Cta. Cte.» y «Tarj. Débito» (las usa FUDO). «Mixto» se borra, o se apaga si está en uso.
-- - movimientos_cuentas y ajustes_saldo, con RPC. Nada se borra: se anula con motivo.
-- - v_cuentas_movimientos: una fila por documento que mueve una cuenta, con signo.
--   El saldo se calcula (cuentas_saldo); no se guarda. G5–G8 la amplían.
-- - historial_registrar respeta app.sin_historial (renombrar una cuenta reescribe
--   el texto de la caja en miles de pagos y no es un cambio de nadie).
-- Down: docs/gastos/down/20261209180000_gastos_cuentas.sql
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 0. Historial: se puede apagar dentro de una transacción.
-- ----------------------------------------------------------------------------
create or replace function public.historial_registrar()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ruido   text[] := array['updated_at', 'created_at', 'fudo_sincronizado_en'];
  v_antes   jsonb;
  v_despues jsonb;
  v_viejo   jsonb;
  v_nuevo   jsonb;
  v_clave   text;
  v_accion  text;
  v_motivo  text := nullif(current_setting('app.motivo', true), '');
begin
  if current_setting('app.sin_historial', true) = 'on' then
    return coalesce(new, old);
  end if;

  if tg_op = 'INSERT' then
    v_nuevo := to_jsonb(new) - v_ruido;
    insert into historial_cambios (tabla, registro_id, accion, despues, motivo)
    values (tg_table_name, v_nuevo->>'id', 'alta', v_nuevo, v_motivo);
    return new;
  elsif tg_op = 'DELETE' then
    v_viejo := to_jsonb(old) - v_ruido;
    insert into historial_cambios (tabla, registro_id, accion, antes, motivo)
    values (tg_table_name, v_viejo->>'id', 'baja', v_viejo, v_motivo);
    return old;
  end if;

  v_viejo := to_jsonb(old) - v_ruido;
  v_nuevo := to_jsonb(new) - v_ruido;
  v_antes := '{}'::jsonb;
  v_despues := '{}'::jsonb;
  for v_clave in select jsonb_object_keys(v_nuevo) loop
    if (v_viejo->v_clave) is distinct from (v_nuevo->v_clave) then
      v_antes := v_antes || jsonb_build_object(v_clave, v_viejo->v_clave);
      v_despues := v_despues || jsonb_build_object(v_clave, v_nuevo->v_clave);
    end if;
  end loop;
  if v_despues = '{}'::jsonb then return new; end if;

  v_accion := case
    when v_despues ? 'anulado_en' and (v_nuevo->>'anulado_en') is not null then 'anulacion'
    when (select count(*) from jsonb_object_keys(v_despues)) = 1 and v_despues ? 'estado' then 'estado'
    else 'edicion'
  end;
  insert into historial_cambios (tabla, registro_id, accion, antes, despues, motivo)
  values (tg_table_name, v_nuevo->>'id', v_accion, v_antes, v_despues, v_motivo);
  return new;
end;
$$;

-- Permisos de tesorería (Admin los tiene por ser Admin).
create or replace function public._tesoreria_ver()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select es_admin() or tiene_permiso('tesoreria.ver') or tiene_permiso('tesoreria.gestionar');
$$;

create or replace function public._tesoreria_gestionar()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select es_admin() or tiene_permiso('tesoreria.gestionar');
$$;

-- Hoy en Argentina.
create or replace function public._hoy_ar()
returns date
language sql
stable
as $$
  select (now() at time zone 'America/Argentina/Buenos_Aires')::date;
$$;

-- ----------------------------------------------------------------------------
-- 1. Cuentas (tabla cajas).
-- ----------------------------------------------------------------------------
select set_config('app.sin_historial', 'on', true);

alter table public.cajas
  add column if not exists tipo                text not null default 'efectivo',
  add column if not exists unidad              text references public.locales_config(sucursal) on update cascade on delete set null,
  add column if not exists razon_social_id     uuid references public.razones_sociales(id) on delete set null,
  add column if not exists banco               text,
  add column if not exists alias_cbu           text,
  add column if not exists saldo_inicial       numeric(14, 2),
  add column if not exists saldo_inicial_fecha date,
  add column if not exists updated_at          timestamptz not null default now();

alter table public.cajas drop constraint if exists cajas_tipo_check;
alter table public.cajas
  add constraint cajas_tipo_check check (tipo in ('efectivo', 'banco', 'mercado_pago', 'tarjeta', 'otra'));
alter table public.cajas drop constraint if exists cajas_saldo_inicial_check;
alter table public.cajas
  add constraint cajas_saldo_inicial_check check ((saldo_inicial is null) = (saldo_inicial_fecha is null));

update public.cajas c
set unidad = l.sucursal
from public.locales_config l
where l.caja_default = c.nombre and c.unidad is null;

select set_config('app.sin_historial', '', true);

-- Lectura: quien ve tesorería o paga gastos (los selectores de cuenta). Escritura: por RPC.
drop policy if exists "cajas_lectura" on public.cajas;
create policy "cajas_lectura" on public.cajas for select to authenticated
  using ((select _tesoreria_ver()) or (select tiene_permiso('gastos.pagar')));

-- ----------------------------------------------------------------------------
-- 2. Formas de pago: tipo.
-- ----------------------------------------------------------------------------
alter table public.formas_pago add column if not exists tipo text;

update public.formas_pago set tipo = case nombre
  when 'Transferencia'      then 'transferencia'
  when 'Efectivo'           then 'efectivo'
  when 'Cheque'             then 'cheque_propio'
  when 'E-Cheq'             then 'echeq_propio'
  when 'Debito automatico'  then 'debito_automatico'
  when 'Tarjeta de credito' then 'tarjeta'
  else 'transferencia'
end
where tipo is null;

insert into public.formas_pago (nombre, tipo) values ('Cta. Cte.', 'cta_cte'), ('Tarj. Débito', 'transferencia')
on conflict (nombre) do update set tipo = excluded.tipo;

alter table public.formas_pago alter column tipo set not null;
alter table public.formas_pago drop constraint if exists formas_pago_tipo_check;
alter table public.formas_pago
  add constraint formas_pago_tipo_check check (tipo in (
    'efectivo', 'transferencia', 'debito_automatico', 'cheque_propio', 'echeq_propio',
    'cheque_terceros', 'tarjeta', 'saldo_a_favor', 'cta_cte'));

-- «Mixto» no se ofrece más: un gasto pagado de dos formas se carga como dos pagos.
-- Si nadie la usa, se borra. Si algo la usa, queda apagada (activo = false) y lo ya
-- cargado no se toca: sigue como transferencia, por el tipo que tomó arriba. Un pago
-- anulado también cuenta como uso: la fila queda y necesita el tipo de su forma. Y un
-- gasto que se repite la copia en el próximo que genera.
do $$
declare
  -- Gasto de prueba que solo existía en la base de prueba (18-11).
  v_gasto uuid := 'a755d00d-32fc-41ae-9c40-b87e79e73704';
begin
  perform _motivo('G4: se borra la forma de pago «Mixto» (gasto de prueba)');
  if exists (select 1 from gastos_pagos where gasto_id = v_gasto and forma_pago = 'Mixto') then
    delete from gastos_pagos where gasto_id = v_gasto;
    delete from gastos_vencimientos where gasto_id = v_gasto;
    delete from gastos_reparto where gasto_id = v_gasto;
    delete from gastos where id = v_gasto;
  end if;
  perform _motivo(null);

  if exists (select 1 from gastos where forma_pago = 'Mixto')
     or exists (select 1 from gastos_pagos where forma_pago = 'Mixto')
     or exists (select 1 from gastos_recurrentes where forma_pago = 'Mixto')
     or exists (select 1 from fudo_pagos where forma_pago = 'Mixto') then
    update formas_pago set activo = false where nombre = 'Mixto';
  else
    delete from formas_pago where nombre = 'Mixto';
  end if;
end $$;

-- ----------------------------------------------------------------------------
-- 3. Movimientos entre cuentas.
-- ----------------------------------------------------------------------------
create table if not exists public.movimientos_cuentas (
  id             uuid primary key default gen_random_uuid(),
  fecha          date not null,
  cuenta_origen  uuid not null references public.cajas(id),
  cuenta_destino uuid not null references public.cajas(id),
  importe        numeric(14, 2) not null check (importe > 0),
  tipo           text not null check (tipo in ('transferencia', 'rendicion_efectivo', 'deposito', 'extraccion', 'pago_tarjeta')),
  motivo         text,
  registrado_por uuid default auth.uid(),
  created_at     timestamptz not null default now(),
  anulado_en     timestamptz,
  anulado_por    uuid,
  anulado_motivo text,
  constraint movimientos_cuentas_distintas check (cuenta_origen <> cuenta_destino)
);
create index if not exists movimientos_cuentas_origen_idx on public.movimientos_cuentas (cuenta_origen, fecha);
create index if not exists movimientos_cuentas_destino_idx on public.movimientos_cuentas (cuenta_destino, fecha);

alter table public.movimientos_cuentas enable row level security;
drop policy if exists "movimientos_cuentas_lectura" on public.movimientos_cuentas;
create policy "movimientos_cuentas_lectura" on public.movimientos_cuentas for select to authenticated
  using ((select _tesoreria_ver()));

-- ----------------------------------------------------------------------------
-- 4. Ajustes de saldo.
-- ----------------------------------------------------------------------------
create table if not exists public.ajustes_saldo (
  id             uuid primary key default gen_random_uuid(),
  cuenta_id      uuid not null references public.cajas(id),
  fecha          date not null,
  saldo_real     numeric(14, 2) not null,
  saldo_sistema  numeric(14, 2) not null,
  diferencia     numeric(14, 2) not null,
  motivo         text not null check (btrim(motivo) <> ''),
  registrado_por uuid default auth.uid(),
  created_at     timestamptz not null default now(),
  anulado_en     timestamptz,
  anulado_por    uuid,
  anulado_motivo text,
  constraint ajustes_saldo_diferencia check (diferencia = saldo_real - saldo_sistema)
);
create index if not exists ajustes_saldo_cuenta_idx on public.ajustes_saldo (cuenta_id, fecha);

alter table public.ajustes_saldo enable row level security;
drop policy if exists "ajustes_saldo_lectura" on public.ajustes_saldo;
create policy "ajustes_saldo_lectura" on public.ajustes_saldo for select to authenticated
  using ((select _tesoreria_ver()));

do $$
declare
  t text;
begin
  foreach t in array array['movimientos_cuentas', 'ajustes_saldo', 'formas_pago'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_historial', t);
    execute format('create trigger %I after insert or update or delete on public.%I for each row execute function public.historial_registrar()',
                   t || '_historial', t);
  end loop;
end $$;

-- ----------------------------------------------------------------------------
-- 5. Vista de movimientos por cuenta y saldo.
--    orden_dia: el saldo inicial abre el día, el ajuste lo cierra.
--    Los pagos con cheque, cta. cte. o saldo a favor no mueven la cuenta (el
--    cheque propio la mueve al debitarse, G6). Una forma que no está en la
--    tabla (las de FUDO viejas) cuenta como que mueve la caja.
-- ----------------------------------------------------------------------------
create or replace view public.v_cuentas_movimientos
with (security_invoker = true) as
with docs as (
  select c.id as cuenta_id, c.saldo_inicial_fecha as fecha, 0 as orden_dia, 'saldo_inicial'::text as tipo,
         'cajas'::text as documento, c.id as documento_id, 'Saldo inicial'::text as descripcion,
         c.saldo_inicial as importe, c.created_at as creado
  from cajas c
  where c.saldo_inicial is not null

  union all
  select m.cuenta_origen, m.fecha, 1, 'movimiento', 'movimientos_cuentas', m.id,
         case m.tipo
           when 'rendicion_efectivo' then 'Rendición de efectivo a '
           when 'deposito' then 'Depósito en '
           when 'extraccion' then 'Extracción a '
           when 'pago_tarjeta' then 'Pago de la tarjeta '
           else 'Transferencia a '
         end || d.nombre || coalesce(' · ' || nullif(btrim(m.motivo), ''), ''),
         -m.importe, m.created_at
  from movimientos_cuentas m
  join cajas d on d.id = m.cuenta_destino
  where m.anulado_en is null

  union all
  select m.cuenta_destino, m.fecha, 1, 'movimiento', 'movimientos_cuentas', m.id,
         case m.tipo
           when 'rendicion_efectivo' then 'Rendición de efectivo de '
           when 'deposito' then 'Depósito desde '
           when 'extraccion' then 'Extracción de '
           when 'pago_tarjeta' then 'Pago de la tarjeta desde '
           else 'Transferencia de '
         end || o.nombre || coalesce(' · ' || nullif(btrim(m.motivo), ''), ''),
         m.importe, m.created_at
  from movimientos_cuentas m
  join cajas o on o.id = m.cuenta_origen
  where m.anulado_en is null

  union all
  select c.id, p.fecha, 1, 'pago', 'gastos_pagos', p.id,
         'Pago a ' || coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'sin proveedor')
           || coalesce(' · ' || nullif(g.comprobante_numero, ''), '')
           || coalesce(' · ' || p.forma_pago, ''),
         -p.monto, p.created_at
  from gastos_pagos p
  join cajas c on c.nombre = p.caja
  join gastos g on g.id = p.gasto_id
  left join proveedores pr on pr.id = g.proveedor_id
  left join formas_pago f on f.nombre = p.forma_pago
  where p.anulado_en is null
    and coalesce(f.tipo, 'efectivo') not in ('cheque_propio', 'echeq_propio', 'cheque_terceros', 'cta_cte', 'saldo_a_favor')

  union all
  select a.cuenta_id, a.fecha, 2, 'ajuste', 'ajustes_saldo', a.id, 'Ajuste · ' || a.motivo, a.diferencia, a.created_at
  from ajustes_saldo a
  where a.anulado_en is null
)
select d.*
from docs d
join cajas c on c.id = d.cuenta_id
where c.saldo_inicial is not null and d.fecha >= c.saldo_inicial_fecha;

-- Saldo de una cuenta al final del día p_hasta. Null si no tiene saldo inicial
-- (o si p_hasta es anterior a él).
create or replace function public.cuentas_saldo(p_cuenta uuid, p_hasta date default null)
returns numeric
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_c     cajas%rowtype;
  v_hasta date := coalesce(p_hasta, _hoy_ar());
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver los saldos.';
  end if;
  select * into v_c from cajas where id = p_cuenta;
  if not found or v_c.saldo_inicial is null or v_hasta < v_c.saldo_inicial_fecha then
    return null;
  end if;
  return coalesce((select sum(importe) from v_cuentas_movimientos where cuenta_id = p_cuenta and fecha <= v_hasta), 0);
end;
$$;

-- Todas las cuentas con saldo de hoy y último ajuste.
create or replace function public.cuentas_resumen()
returns table (
  id uuid, nombre text, tipo text, unidad text, razon_social_id uuid, banco text, alias_cbu text,
  saldo_inicial numeric, saldo_inicial_fecha date, activo boolean, saldo numeric, ultimo_ajuste date
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_hoy date := _hoy_ar();
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver los saldos.';
  end if;
  return query
  select c.id, c.nombre, c.tipo, c.unidad, c.razon_social_id, c.banco, c.alias_cbu,
         c.saldo_inicial, c.saldo_inicial_fecha, coalesce(c.activo, true),
         case when c.saldo_inicial is null or v_hoy < c.saldo_inicial_fecha then null
              else coalesce(s.total, 0) end,
         a.ultima
  from cajas c
  left join lateral (
    select sum(v.importe) as total from v_cuentas_movimientos v where v.cuenta_id = c.id and v.fecha <= v_hoy
  ) s on true
  left join lateral (
    select max(x.fecha) as ultima from ajustes_saldo x where x.cuenta_id = c.id and x.anulado_en is null
  ) a on true
  order by c.nombre;
end;
$$;

-- Detalle de una cuenta: cada línea con el saldo que queda. Los movimientos y
-- ajustes anulados se ven (sin acumulado) pero no suman.
create or replace function public.cuentas_movimientos(p_cuenta uuid, p_desde date default null, p_hasta date default null)
returns table (
  orden bigint, fecha date, tipo text, documento text, documento_id uuid, descripcion text,
  importe numeric, acumulado numeric, anulado boolean, anulado_motivo text
)
language plpgsql
stable
security definer
set search_path = public
as $$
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
           case when m.cuenta_origen = p_cuenta then 'Salida a ' || d.nombre else 'Entrada desde ' || o.nombre end as descripcion,
           case when m.cuenta_origen = p_cuenta then -m.importe else m.importe end as importe,
           null::numeric as acumulado, true as anulado, m.anulado_motivo
    from movimientos_cuentas m
    join cajas o on o.id = m.cuenta_origen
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
$$;

-- ----------------------------------------------------------------------------
-- 6. RPC de escritura.
-- ----------------------------------------------------------------------------
create or replace function public._cuenta_con_saldo(p_cuenta uuid, p_fecha date)
returns cajas
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_c cajas%rowtype;
begin
  select * into v_c from cajas where id = p_cuenta;
  if not found then
    raise exception 'No encontré esa cuenta.';
  end if;
  if v_c.saldo_inicial is null then
    raise exception 'Cargá el saldo inicial de % en Parámetros › Cuentas.', v_c.nombre;
  end if;
  if p_fecha < v_c.saldo_inicial_fecha then
    raise exception 'La fecha es anterior al saldo inicial de % (%).', v_c.nombre, to_char(v_c.saldo_inicial_fecha, 'DD/MM/YYYY');
  end if;
  return v_c;
end;
$$;

create or replace function public.movimientos_registrar(
  p_fecha date,
  p_origen uuid,
  p_destino uuid,
  p_importe numeric,
  p_tipo text,
  p_motivo text default null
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
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para mover plata entre cuentas.';
  end if;
  if p_tipo is null or p_tipo not in ('transferencia', 'rendicion_efectivo', 'deposito', 'extraccion', 'pago_tarjeta') then
    raise exception 'Elegí qué tipo de movimiento es.';
  end if;
  if p_tipo = 'pago_tarjeta' then
    raise exception 'El pago de la tarjeta se registra desde Tarjeta de crédito.';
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
  if v_o.tipo = 'tarjeta' or v_d.tipo = 'tarjeta' then
    raise exception 'Las tarjetas se mueven desde Tarjeta de crédito.';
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
  return v_id;
end;
$$;

create or replace function public.movimientos_anular(p_id uuid, p_motivo text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_m movimientos_cuentas%rowtype;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para anular movimientos.';
  end if;
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Escribí el motivo de la anulación.';
  end if;
  select * into v_m from movimientos_cuentas where id = p_id for update;
  if not found then
    raise exception 'No encontré ese movimiento.';
  end if;
  if v_m.anulado_en is not null then
    raise exception 'Ese movimiento ya está anulado.';
  end if;
  perform _motivo(p_motivo);
  update movimientos_cuentas
  set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo)
  where id = p_id;
  perform _motivo(null);
end;
$$;

create or replace function public.cuentas_ajustar_saldo(p_cuenta uuid, p_fecha date, p_saldo_real numeric, p_motivo text)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_fecha   date := coalesce(p_fecha, _hoy_ar());
  v_sistema numeric;
  v_id      uuid;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para ajustar saldos.';
  end if;
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Escribí el motivo del ajuste.';
  end if;
  if p_saldo_real is null then
    raise exception 'Poné el saldo real.';
  end if;
  if v_fecha > _hoy_ar() then
    raise exception 'La fecha no puede ser posterior a hoy.';
  end if;
  perform _cuenta_con_saldo(p_cuenta, v_fecha);
  v_sistema := cuentas_saldo(p_cuenta, v_fecha);

  insert into ajustes_saldo (cuenta_id, fecha, saldo_real, saldo_sistema, diferencia, motivo)
  values (p_cuenta, v_fecha, round(p_saldo_real, 2), v_sistema, round(p_saldo_real, 2) - v_sistema, btrim(p_motivo))
  returning id into v_id;
  return v_id;
end;
$$;

create or replace function public.ajustes_anular(p_id uuid, p_motivo text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_a ajustes_saldo%rowtype;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para anular ajustes.';
  end if;
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Escribí el motivo de la anulación.';
  end if;
  select * into v_a from ajustes_saldo where id = p_id for update;
  if not found then
    raise exception 'No encontré ese ajuste.';
  end if;
  if v_a.anulado_en is not null then
    raise exception 'Ese ajuste ya está anulado.';
  end if;
  perform _motivo(p_motivo);
  update ajustes_saldo
  set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo)
  where id = p_id;
  perform _motivo(null);
end;
$$;

-- Alta y edición de una cuenta (Parámetros › Cuentas). Solo cambia las claves que vienen.
-- Renombrar reescribe el texto de la caja en los pagos y en los pagos de FUDO.
create or replace function public.cuentas_guardar(p_id uuid default null, p_datos jsonb default '{}'::jsonb)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_d      jsonb := coalesce(p_datos, '{}'::jsonb);
  v_c      cajas%rowtype;
  v_nombre text;
  v_tipo   text;
  v_saldo  numeric;
  v_fecha  date;
  v_id     uuid;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para editar cuentas.';
  end if;

  if p_id is not null then
    select * into v_c from cajas where id = p_id for update;
    if not found then
      raise exception 'No encontré esa cuenta.';
    end if;
  end if;

  v_nombre := case when v_d ? 'nombre' then nullif(btrim(v_d->>'nombre'), '') else v_c.nombre end;
  v_tipo   := case when v_d ? 'tipo' then nullif(v_d->>'tipo', '') else coalesce(v_c.tipo, 'efectivo') end;
  v_saldo  := case when v_d ? 'saldo_inicial' then nullif(v_d->>'saldo_inicial', '')::numeric else v_c.saldo_inicial end;
  v_fecha  := case when v_d ? 'saldo_inicial_fecha' then nullif(v_d->>'saldo_inicial_fecha', '')::date else v_c.saldo_inicial_fecha end;

  if v_nombre is null then
    raise exception 'Poné el nombre de la cuenta.';
  end if;
  if exists (select 1 from cajas where lower(btrim(nombre)) = lower(v_nombre) and id is distinct from p_id) then
    raise exception 'Ya hay una cuenta que se llama %.', v_nombre;
  end if;
  if v_tipo is null or v_tipo not in ('efectivo', 'banco', 'mercado_pago', 'tarjeta', 'otra') then
    raise exception 'Elegí el tipo de cuenta.';
  end if;
  if v_saldo is not null and v_fecha is null then
    raise exception 'Poné la fecha del saldo inicial.';
  end if;
  if v_saldo is null and v_fecha is not null then
    raise exception 'Poné el saldo inicial.';
  end if;
  if v_d ? 'unidad' and nullif(v_d->>'unidad', '') is not null
     and not exists (select 1 from locales_config where sucursal = v_d->>'unidad') then
    raise exception 'No encontré la unidad %.', v_d->>'unidad';
  end if;

  if p_id is null then
    insert into cajas (nombre, tipo, unidad, razon_social_id, banco, alias_cbu, saldo_inicial, saldo_inicial_fecha, activo)
    values (v_nombre, v_tipo, nullif(v_d->>'unidad', ''), nullif(v_d->>'razon_social_id', '')::uuid,
            nullif(btrim(v_d->>'banco'), ''), nullif(btrim(v_d->>'alias_cbu'), ''), v_saldo, v_fecha,
            coalesce((v_d->>'activo')::boolean, true))
    returning id into v_id;
    return v_id;
  end if;

  perform _motivo(v_d->>'motivo');
  if v_nombre <> v_c.nombre then
    perform set_config('app.sin_historial', 'on', true);
    update gastos_pagos set caja = v_nombre where caja = v_c.nombre;
    update fudo_pagos set caja = v_nombre where caja = v_c.nombre;
    perform set_config('app.sin_historial', '', true);
  end if;
  update cajas set
    nombre = v_nombre,
    tipo = v_tipo,
    unidad = case when v_d ? 'unidad' then nullif(v_d->>'unidad', '') else unidad end,
    razon_social_id = case when v_d ? 'razon_social_id' then nullif(v_d->>'razon_social_id', '')::uuid else razon_social_id end,
    banco = case when v_d ? 'banco' then nullif(btrim(v_d->>'banco'), '') else banco end,
    alias_cbu = case when v_d ? 'alias_cbu' then nullif(btrim(v_d->>'alias_cbu'), '') else alias_cbu end,
    saldo_inicial = v_saldo,
    saldo_inicial_fecha = v_fecha,
    activo = case when v_d ? 'activo' then (v_d->>'activo')::boolean else activo end,
    updated_at = now()
  where id = p_id;
  perform _motivo(null);
  return p_id;
end;
$$;
