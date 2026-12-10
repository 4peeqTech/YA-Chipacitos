-- ============================================================================
-- Gastos G7 (2026-12-10): cobros a mano y cobros de FUDO. Épica Gastos y pagos.
--
-- - cobros (nueva): fecha, cliente, unidad, forma (efectivo, transferencia,
--   cheque o E-Cheq de terceros), cuenta (no con cheques), importe, concepto y
--   anulación. cobros_registrar manda los cheques a la cartera con su cobro_id
--   (el importe es su suma); cobros_anular no anula si un cheque ya salió de la
--   cartera. Reemplaza a cheques_cartera_cargar (G6, provisoria): se borra.
-- - Cobros de FUDO: fudo_cobros_dia (total por local, día de Argentina, caja y
--   medio) y cuentas_medios_fudo (local + medio → cuenta, o «no suma»).
--   fudo_cobros_aplicar reescribe un rango de un local (solo el servidor) y
--   siembra los medios nuevos: Efectivo → caja_default del local; Mercado
--   Pago, QR o transferencia → la única cuenta MP activa del local; tarjetas y
--   apps de delivery → no suman. Cada importación queda en fudo_cobros_sync.
--   Fudo /payments no trae la caja: caja_fudo queda vacía (el mapeo es por medio).
-- - v_cuentas_movimientos: suma los cobros con cuenta y los de FUDO mapeados.
-- - v_cheques: el cliente y la fecha del cobro. Clientes: también los lee
--   quien solo gestiona tesorería (_tesoreria_ver).
-- Solo agrega (y borra una función que nadie más usa): se puede aplicar antes del merge.
-- Down: docs/gastos/down/20261210160000_gastos_cobros.sql
-- ============================================================================

-- ---------------------------------------------------------------------------- 1. formas
alter table public.formas_pago drop constraint if exists formas_pago_tipo_check;
alter table public.formas_pago
  add constraint formas_pago_tipo_check check (tipo in (
    'efectivo', 'transferencia', 'debito_automatico', 'cheque_propio', 'echeq_propio',
    'cheque_terceros', 'echeq_terceros', 'tarjeta', 'saldo_a_favor', 'cta_cte'));
insert into public.formas_pago (nombre, tipo) values ('E-Cheq de terceros', 'echeq_terceros')
on conflict (nombre) do update set tipo = excluded.tipo;

-- Qué cuenta lleva cada forma al cobrar (lib/gastos/formas.ts, cuentaDeCobro).
create or replace function public._cobro_cuenta_valida(p_forma_tipo text, p_cuenta_tipo text)
returns boolean
language sql
immutable
as $$
  select coalesce(case p_forma_tipo
    when 'efectivo' then p_cuenta_tipo = 'efectivo'
    when 'transferencia' then p_cuenta_tipo in ('banco', 'mercado_pago', 'otra')
    else false
  end, false);
$$;

-- ---------------------------------------------------------------------------- 2. cobros
create table if not exists public.cobros (
  id              uuid primary key default gen_random_uuid(),
  fecha           date not null,
  cliente_id      uuid not null references public.clientes(id),
  unidad          text not null references public.locales_config(sucursal) on update cascade,
  forma_pago      text not null,
  cuenta_id       uuid references public.cajas(id),
  importe         numeric(14, 2) not null check (importe > 0),
  concepto        text,
  registrado_por  uuid default auth.uid(),
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  anulado_en      timestamptz,
  anulado_por     uuid,
  anulado_motivo  text
);
create index if not exists cobros_fecha_idx on public.cobros (fecha desc);
create index if not exists cobros_cuenta_idx on public.cobros (cuenta_id, fecha) where anulado_en is null and cuenta_id is not null;
create index if not exists cobros_cliente_idx on public.cobros (cliente_id);

alter table public.cobros enable row level security;
drop policy if exists "cobros_lectura" on public.cobros;
create policy "cobros_lectura" on public.cobros for select to authenticated
  using ((select es_admin()) or (select _tesoreria_ver()));

drop trigger if exists cobros_historial on public.cobros;
create trigger cobros_historial after insert or update or delete on public.cobros
  for each row execute function public.historial_registrar();

alter table public.cheques drop constraint if exists cheques_cobro_fk;
alter table public.cheques add constraint cheques_cobro_fk foreign key (cobro_id) references public.cobros(id);
create index if not exists cheques_cobro_idx on public.cheques (cobro_id) where cobro_id is not null;

-- Clientes: también quien solo gestiona tesorería (registra cobros).
drop policy if exists "clientes_lectura" on public.clientes;
create policy "clientes_lectura" on public.clientes for select to authenticated
  using ((select es_admin()) or (select _tesoreria_ver()));

drop function if exists public.cheques_cartera_cargar(jsonb);

-- p_cobro: {fecha, cliente_id, unidad, forma, cuenta_id, importe, concepto}
-- p_cheques (con cheque de terceros): [{numero, banco, librador, cuit_librador, importe, fecha_emision, fecha_cobro}]
create or replace function public.cobros_registrar(p_cobro jsonb, p_cheques jsonb default '[]'::jsonb)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_fecha    date := nullif(p_cobro->>'fecha', '')::date;
  v_cliente  clientes%rowtype;
  v_unidad   text := nullif(btrim(p_cobro->>'unidad'), '');
  v_forma    formas_pago%rowtype;
  v_cuenta   cajas%rowtype;
  v_importe  numeric := round(coalesce(nullif(p_cobro->>'importe', '')::numeric, 0), 2);
  v_cheques  jsonb := coalesce(p_cheques, '[]'::jsonb);
  v_con_ch   boolean;
  v_id       uuid;
  v_txt      text;
  r          record;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para registrar cobros.';
  end if;
  if v_fecha is null then
    raise exception 'Elegí la fecha del cobro.';
  end if;
  if v_fecha > _hoy_ar() then
    raise exception 'La fecha no puede ser posterior a hoy.';
  end if;
  select * into v_cliente from clientes where id = nullif(p_cobro->>'cliente_id', '')::uuid;
  if not found then
    raise exception 'Elegí el cliente.';
  end if;
  if v_unidad is null or not exists (select 1 from locales_config where sucursal = v_unidad) then
    raise exception 'Elegí la unidad que cobró.';
  end if;
  select * into v_forma from formas_pago where nombre = btrim(p_cobro->>'forma');
  if not found or v_forma.tipo not in ('efectivo', 'transferencia', 'cheque_terceros', 'echeq_terceros') then
    raise exception 'Elegí cómo se cobró: efectivo, transferencia o cheque.';
  end if;
  v_con_ch := v_forma.tipo in ('cheque_terceros', 'echeq_terceros');

  if v_con_ch then
    if jsonb_typeof(v_cheques) <> 'array' or jsonb_array_length(v_cheques) = 0 then
      raise exception 'Cargá los cheques que te dieron: número, banco, fecha de cobro e importe.';
    end if;
    for r in select x from jsonb_array_elements(v_cheques) x loop
      v_txt := nullif(btrim(r.x->>'numero'), '');
      if v_txt is null then
        raise exception 'Poné el número de cada cheque.';
      end if;
      if nullif(btrim(r.x->>'banco'), '') is null then
        raise exception 'Poné el banco del cheque N° %.', v_txt;
      end if;
      if coalesce(nullif(r.x->>'importe', '')::numeric, 0) <= 0 then
        raise exception 'El importe del cheque N° % tiene que ser mayor que cero.', v_txt;
      end if;
      if nullif(r.x->>'fecha_cobro', '') is null then
        raise exception 'Poné la fecha de cobro del cheque N° %.', v_txt;
      end if;
      if nullif(r.x->>'fecha_emision', '') is not null and (r.x->>'fecha_cobro')::date < (r.x->>'fecha_emision')::date then
        raise exception 'La fecha de cobro del cheque N° % no puede ser anterior a su emisión.', v_txt;
      end if;
      if exists (select 1 from cheques where tipo in ('terceros', 'echeq_terceros') and estado <> 'anulado'
                 and btrim(numero) = v_txt and lower(btrim(banco)) = lower(btrim(r.x->>'banco'))) then
        raise exception 'El cheque N° % del % ya está cargado.', v_txt, btrim(r.x->>'banco');
      end if;
    end loop;
    select btrim(x->>'numero') into v_txt from jsonb_array_elements(v_cheques) x
    group by btrim(x->>'numero'), lower(btrim(x->>'banco')) having count(*) > 1 limit 1;
    if v_txt is not null then
      raise exception 'El cheque N° % está dos veces en el cobro.', v_txt;
    end if;
    select round(sum((x->>'importe')::numeric), 2) into v_importe from jsonb_array_elements(v_cheques) x;
  else
    if v_importe <= 0 then
      raise exception 'El importe tiene que ser mayor que cero.';
    end if;
    select * into v_cuenta from cajas where id = nullif(p_cobro->>'cuenta_id', '')::uuid;
    if not found then
      raise exception 'Elegí a qué cuenta entra la plata.';
    end if;
    if not _cobro_cuenta_valida(v_forma.tipo, v_cuenta.tipo) then
      raise exception 'Con % la plata entra a una cuenta de tipo %: % es de tipo %.', v_forma.nombre,
        case v_forma.tipo when 'efectivo' then 'efectivo' else 'banco, Mercado Pago u otra' end, v_cuenta.nombre, v_cuenta.tipo;
    end if;
  end if;

  insert into cobros (fecha, cliente_id, unidad, forma_pago, cuenta_id, importe, concepto)
  values (v_fecha, v_cliente.id, v_unidad, v_forma.nombre, case when v_con_ch then null else v_cuenta.id end, v_importe,
          nullif(btrim(p_cobro->>'concepto'), ''))
  returning id into v_id;

  if v_con_ch then
    insert into cheques (tipo, numero, banco, librador, cuit_librador, importe, fecha_emision, fecha_cobro, estado, cobro_id)
    select case when v_forma.tipo = 'echeq_terceros' then 'echeq_terceros' else 'terceros' end,
           btrim(x->>'numero'), btrim(x->>'banco'),
           coalesce(nullif(btrim(x->>'librador'), ''), v_cliente.nombre),
           coalesce(nullif(btrim(x->>'cuit_librador'), ''), case when nullif(btrim(x->>'librador'), '') is null then v_cliente.cuit end),
           round((x->>'importe')::numeric, 2), nullif(x->>'fecha_emision', '')::date, (x->>'fecha_cobro')::date, 'en_cartera', v_id
    from jsonb_array_elements(v_cheques) x;
  end if;
  return v_id;
end;
$$;

create or replace function public.cobros_anular(p_id uuid, p_motivo text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_c cobros%rowtype;
  r   record;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para anular cobros.';
  end if;
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Contá por qué se anula el cobro.';
  end if;
  select * into v_c from cobros where id = p_id for update;
  if not found then
    raise exception 'No encontramos ese cobro. Recargá la página.';
  end if;
  if v_c.anulado_en is not null then
    raise exception 'Ese cobro ya está anulado. Recargá la página para verlo al día.';
  end if;
  perform 1 from cheques where cobro_id = p_id order by id for update;
  -- Un cheque que ya salió de la cartera (endosado, depositado, o rechazado después de eso) ataja la anulación.
  select numero, estado into r from cheques
  where cobro_id = p_id
    and (estado in ('endosado', 'depositado') or (estado = 'rechazado' and (pago_id is not null or deposito_fecha is not null)))
  order by numero limit 1;
  if found then
    raise exception 'El cheque N° % ya está %: no se puede anular el cobro.', r.numero, _cheque_estado_texto(r.estado);
  end if;
  perform _motivo(p_motivo);
  update cobros set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo), updated_at = now() where id = p_id;
  update cheques set estado = 'anulado', anulado_motivo = btrim(p_motivo), updated_at = now()
  where cobro_id = p_id and estado = 'en_cartera';
  perform _motivo(null);
end;
$$;

-- ---------------------------------------------------------------------------- 3. cobros de FUDO
create table if not exists public.fudo_cobros_dia (
  id              uuid primary key default gen_random_uuid(),
  local           text not null references public.locales_config(sucursal) on update cascade,
  fecha           date not null,
  caja_fudo       text not null default '',
  medio           text not null,
  importe         numeric(14, 2) not null,
  actualizado_en  timestamptz not null default now(),
  unique (local, fecha, caja_fudo, medio)
);
create index if not exists fudo_cobros_dia_medio_idx on public.fudo_cobros_dia (local, medio, fecha);

create table if not exists public.cuentas_medios_fudo (
  id          uuid primary key default gen_random_uuid(),
  local       text not null references public.locales_config(sucursal) on update cascade,
  medio       text not null,
  cuenta_id   uuid references public.cajas(id),
  -- Decidido que no va a ninguna cuenta (tarjetas, apps de delivery): no avisa como «sin mapear».
  no_suma     boolean not null default false,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (local, medio),
  check (not (no_suma and cuenta_id is not null))
);

create table if not exists public.fudo_cobros_sync (
  id             uuid primary key default gen_random_uuid(),
  local          text not null references public.locales_config(sucursal) on update cascade,
  origen         text not null check (origen in ('pantalla', 'boton', 'cron', 'script')),
  desde          date,
  hasta          date,
  creado_en      timestamptz not null default clock_timestamp(),
  ok             boolean not null,
  filas          int,
  total          numeric(14, 2),
  error          text
);
create index if not exists fudo_cobros_sync_local_idx on public.fudo_cobros_sync (local, creado_en desc);

alter table public.fudo_cobros_dia enable row level security;
alter table public.cuentas_medios_fudo enable row level security;
alter table public.fudo_cobros_sync enable row level security;
drop policy if exists "fudo_cobros_dia_lectura" on public.fudo_cobros_dia;
create policy "fudo_cobros_dia_lectura" on public.fudo_cobros_dia for select to authenticated
  using ((select es_admin()) or (select _tesoreria_ver()));
drop policy if exists "cuentas_medios_fudo_lectura" on public.cuentas_medios_fudo;
create policy "cuentas_medios_fudo_lectura" on public.cuentas_medios_fudo for select to authenticated
  using ((select es_admin()) or (select _tesoreria_ver()));
drop policy if exists "fudo_cobros_sync_lectura" on public.fudo_cobros_sync;
create policy "fudo_cobros_sync_lectura" on public.fudo_cobros_sync for select to authenticated
  using ((select es_admin()) or (select _tesoreria_ver()));

drop trigger if exists cuentas_medios_fudo_historial on public.cuentas_medios_fudo;
create trigger cuentas_medios_fudo_historial after insert or update or delete on public.cuentas_medios_fudo
  for each row execute function public.historial_registrar();

-- p_filas: [{fecha, caja_fudo, medio, importe}] ya agregadas por día de Argentina, caja y medio.
-- Reescribe [p_desde, p_hasta] del local. Solo la llama el servidor (service role).
create or replace function public.fudo_cobros_aplicar(p_local text, p_desde date, p_hasta date, p_filas jsonb, p_origen text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_caja   uuid;
  v_mp     uuid;
  v_n      int;
  v_total  numeric;
  v_nuevos int;
begin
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

  delete from fudo_cobros_dia where local = p_local and fecha between p_desde and p_hasta;
  insert into fudo_cobros_dia (local, fecha, caja_fudo, medio, importe)
  select p_local, (x->>'fecha')::date, coalesce(btrim(x->>'caja_fudo'), ''), btrim(x->>'medio'), round(sum((x->>'importe')::numeric), 2)
  from jsonb_array_elements(coalesce(p_filas, '[]'::jsonb)) x
  where nullif(btrim(x->>'medio'), '') is not null
  group by 1, 2, 3, 4;
  get diagnostics v_n = row_count;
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

  insert into fudo_cobros_sync (local, origen, desde, hasta, ok, filas, total)
  values (p_local, p_origen, p_desde, p_hasta, true, v_n, v_total);
  return jsonb_build_object('filas', v_n, 'total', v_total, 'medios_nuevos', v_nuevos);
end;
$$;

create or replace function public.fudo_cobros_registrar_error(p_local text, p_desde date, p_hasta date, p_origen text, p_error text)
returns void
language sql
volatile
security definer
set search_path = public
as $$
  insert into fudo_cobros_sync (local, origen, desde, hasta, ok, error)
  values (p_local, p_origen, p_desde, p_hasta, false, left(p_error, 500));
$$;

-- Parámetros › Medios de Fudo: la cuenta de un medio, o «no suma».
create or replace function public.cuentas_medios_fudo_guardar(p_id uuid, p_cuenta_id uuid, p_no_suma boolean)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_m cuentas_medios_fudo%rowtype;
  v_c cajas%rowtype;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para cambiar los medios de Fudo.';
  end if;
  select * into v_m from cuentas_medios_fudo where id = p_id for update;
  if not found then
    raise exception 'No encontramos ese medio. Recargá la página.';
  end if;
  if p_cuenta_id is not null then
    if coalesce(p_no_suma, false) then
      raise exception 'Un medio que no suma no lleva cuenta.';
    end if;
    select * into v_c from cajas where id = p_cuenta_id;
    if not found then
      raise exception 'No encontramos esa cuenta. Recargá la página.';
    end if;
    if v_c.tipo = 'tarjeta' then
      raise exception 'Lo que se cobra en Fudo no entra a una tarjeta: elegí una caja, un banco o Mercado Pago.';
    end if;
  end if;
  update cuentas_medios_fudo set cuenta_id = p_cuenta_id, no_suma = coalesce(p_no_suma, false) and p_cuenta_id is null, updated_at = now()
  where id = p_id;
end;
$$;

-- Medios de Fudo que no van a ninguna cuenta sin que nadie lo haya decidido, con lo cobrado en los últimos 60 días.
create or replace function public.cuentas_fudo_sin_mapear()
returns table (id uuid, local text, medio text, importe numeric, ultimo date)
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
  select m.id, m.local, m.medio, coalesce(sum(f.importe), 0), max(f.fecha)
  from cuentas_medios_fudo m
  left join fudo_cobros_dia f on f.local = m.local and f.medio = m.medio and f.fecha >= _hoy_ar() - 60
  where m.cuenta_id is null and not m.no_suma
  group by m.id, m.local, m.medio
  order by m.local, m.medio;
end;
$$;

-- ---------------------------------------------------------------------------- 4. vistas
create or replace view public.v_cheques
with (security_invoker = true) as
select ch.*,
       c.nombre  as cuenta_nombre,
       d.nombre  as deposito_cuenta_nombre,
       p.fecha   as pago_fecha,
       p.anulado_en as pago_anulado_en,
       p.proveedor_id,
       pr.nombre as proveedor_nombre,
       rp.nombre as registrado_por_nombre,
       coalesce((select sum(-a.monto) from gastos_pagos a where a.cheque_id = ch.id), 0) as revertido,
       co.fecha  as cobro_fecha,
       cl.nombre as cliente_nombre
from cheques ch
left join cajas c on c.id = ch.cuenta_id
left join cajas d on d.id = ch.deposito_cuenta_id
left join pagos p on p.id = ch.pago_id
left join proveedores pr on pr.id = p.proveedor_id
left join profiles rp on rp.id = ch.registrado_por
left join cobros co on co.id = ch.cobro_id
left join clientes cl on cl.id = co.cliente_id;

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
         _movimiento_descripcion(m.tipo, true, d.nombre, m.motivo),
         -m.importe, m.created_at
  from movimientos_cuentas m
  join cajas d on d.id = m.cuenta_destino
  where m.anulado_en is null

  union all
  select m.cuenta_destino, m.fecha, 1, 'movimiento', 'movimientos_cuentas', m.id,
         _movimiento_descripcion(m.tipo, false, o.nombre, m.motivo),
         m.importe, m.created_at
  from movimientos_cuentas m
  join cajas o on o.id = m.cuenta_origen
  where m.anulado_en is null

  union all
  select c.id, p.fecha, 1, 'pago', 'pagos', p.id,
         'Pago a ' || coalesce(pr.nombre, ap.fudo_prov, 'sin proveedor')
           || case when ap.n > 1 then ' · ' || ap.n || ' gastos' else coalesce(' · ' || ap.comp, '') end
           || coalesce(' · ' || p.forma_pago, ''),
         -p.importe, p.created_at
  from pagos p
  join cajas c on c.id = p.cuenta_id
  left join proveedores pr on pr.id = p.proveedor_id
  left join formas_pago f on f.nombre = p.forma_pago
  left join lateral (
    select count(*) as n, min(g.comprobante_numero) as comp, min(nullif(g.fudo_proveedor, '')) as fudo_prov
    from gastos_pagos a join gastos g on g.id = a.gasto_id where a.pago_id = p.id
  ) ap on true
  where p.anulado_en is null
    and _forma_mueve_cuenta(f.tipo, c.tipo)

  union all
  -- G6: el cheque propio baja la cuenta emisora cuando se debita.
  select ch.cuenta_id, ch.debito_fecha, 1, 'cheque', 'cheques', ch.id,
         'Débito ' || _cheque_tipo_texto(ch.tipo) || ' N° ' || ch.numero || coalesce(' · ' || pr.nombre, ''),
         -ch.importe, ch.created_at
  from cheques ch
  left join pagos p on p.id = ch.pago_id
  left join proveedores pr on pr.id = p.proveedor_id
  where ch.tipo in ('propio', 'echeq_propio') and ch.estado = 'debitado'

  union all
  -- G6: el cheque de terceros depositado suma a la cuenta...
  select ch.deposito_cuenta_id, ch.deposito_fecha, 1, 'cheque', 'cheques', ch.id,
         'Depósito ' || _cheque_tipo_texto(ch.tipo) || ' N° ' || ch.numero || coalesce(' · ' || ch.librador, ''),
         ch.importe, ch.created_at
  from cheques ch
  where ch.tipo in ('terceros', 'echeq_terceros') and ch.deposito_fecha is not null and ch.estado in ('depositado', 'rechazado')

  union all
  -- ...y si vuelve rechazado, resta en la fecha del rechazo (sin tocar el pasado).
  select ch.deposito_cuenta_id, ch.rechazo_fecha, 1, 'cheque', 'cheques', ch.id,
         'Rechazo ' || _cheque_tipo_texto(ch.tipo) || ' N° ' || ch.numero || coalesce(' · ' || ch.rechazo_motivo, ''),
         -ch.importe, ch.updated_at
  from cheques ch
  where ch.tipo in ('terceros', 'echeq_terceros') and ch.deposito_fecha is not null and ch.estado = 'rechazado'

  union all
  -- G7: lo cobrado a mano entra a su cuenta (los cobros con cheque van a la cartera, sin cuenta).
  select co.cuenta_id, co.fecha, 1, 'cobro', 'cobros', co.id,
         'Cobro de ' || cl.nombre || coalesce(' · ' || co.concepto, '') || ' · ' || co.forma_pago,
         co.importe, co.created_at
  from cobros co
  join clientes cl on cl.id = co.cliente_id
  where co.anulado_en is null and co.cuenta_id is not null

  union all
  -- G7: lo cobrado en los locales con Fudo, por día y medio, si el medio tiene cuenta.
  select m.cuenta_id, f.fecha, 1, 'cobro_fudo', 'fudo_cobros_dia', f.id,
         'Cobros Fudo · ' || f.local || ' · ' || f.medio,
         f.importe, f.actualizado_en
  from fudo_cobros_dia f
  join cuentas_medios_fudo m on m.local = f.local and m.medio = f.medio
  where m.cuenta_id is not null

  union all
  select a.cuenta_id, a.fecha, 2, 'ajuste', 'ajustes_saldo', a.id, 'Ajuste · ' || a.motivo, a.diferencia, a.created_at
  from ajustes_saldo a
  where a.anulado_en is null
)
select d.*
from docs d
join cajas c on c.id = d.cuenta_id
where c.saldo_inicial is not null and d.fecha >= c.saldo_inicial_fecha;

-- ---------------------------------------------------------------------------- 5. permisos
revoke all on table public.cobros from anon;
revoke insert, update, delete, truncate on table public.cobros from authenticated;
revoke all on table public.fudo_cobros_dia from anon;
revoke insert, update, delete, truncate on table public.fudo_cobros_dia from authenticated;
revoke all on table public.cuentas_medios_fudo from anon;
revoke insert, update, delete, truncate on table public.cuentas_medios_fudo from authenticated;
revoke all on table public.fudo_cobros_sync from anon;
revoke insert, update, delete, truncate on table public.fudo_cobros_sync from authenticated;
revoke all on function public.cobros_registrar(jsonb, jsonb) from public, anon;
revoke all on function public.cobros_anular(uuid, text) from public, anon;
revoke all on function public.cuentas_medios_fudo_guardar(uuid, uuid, boolean) from public, anon;
revoke all on function public.cuentas_fudo_sin_mapear() from public, anon;
grant execute on function public.cobros_registrar(jsonb, jsonb) to authenticated;
grant execute on function public.cobros_anular(uuid, text) to authenticated;
grant execute on function public.cuentas_medios_fudo_guardar(uuid, uuid, boolean) to authenticated;
grant execute on function public.cuentas_fudo_sin_mapear() to authenticated;
-- Solo el servidor (service role) importa los cobros de Fudo.
revoke all on function public.fudo_cobros_aplicar(text, date, date, jsonb, text) from public, anon, authenticated;
revoke all on function public.fudo_cobros_registrar_error(text, date, date, text, text) from public, anon, authenticated;
grant execute on function public.fudo_cobros_aplicar(text, date, date, jsonb, text) to service_role;
grant execute on function public.fudo_cobros_registrar_error(text, date, date, text, text) to service_role;
