-- ============================================================================
-- Gastos G5 (2026-12-10): el pago es un documento. Épica Gastos y pagos.
--
-- - pagos (nueva): fecha, proveedor, forma, cuenta (FK a cajas), importe,
--   comprobante, origen (app · fudo), nota y anulación. Un solo proveedor.
-- - gastos_pagos pasa a ser la tabla de aplicaciones: pago_id obligatorio,
--   cheque_id (G6) y montos negativos (la NC se aplica en negativo). Cada fila
--   vieja se migra a un pago propio CON EL MISMO ID, así lo pagado por gasto no
--   cambia (scripts/gastos-pagos-comparar.sh lo verifica).
-- - pagado(gasto) = signo · Σ aplicaciones de pagos vivos.
-- - saldo_a_favor(proveedor) = Σ (importe del pago − Σ sus aplicaciones). Un
--   pago con la forma «Saldo a favor» tiene importe 0 y lo consume.
-- - pagos_registrar / pagos_anular / proveedores_saldo_favor /
--   gastos_vencimientos_saldo / gastos_agenda. Las RPC de antes
--   (gastos_registrar_pago, gastos_anular_pago) quedan como envoltorio.
-- - Débito automático: gastos_recurrentes.cuenta_debito_id.
-- NO SOLO AGREGA (borra columnas de gastos_pagos): se aplica en dev junto con
-- el merge a qa.
-- Down: docs/gastos/down/20261210120000_gastos_pagos_documento.sql
-- ============================================================================

-- ---------------------------------------------------------------------------- 1. pagos
create table if not exists public.pagos (
  id               uuid primary key default gen_random_uuid(),
  fecha            date not null,
  proveedor_id     uuid references public.proveedores(id),
  forma_pago       text,
  cuenta_id        uuid references public.cajas(id),
  importe          numeric(14, 2) not null check (importe >= 0),
  comprobante_url  text,
  origen           text not null default 'app' check (origen in ('app', 'fudo')),
  fudo_payment_id  text,
  nota             text,
  registrado_por   uuid default auth.uid(),
  created_at       timestamptz not null default now(),
  anulado_en       timestamptz,
  anulado_por      uuid,
  anulado_motivo   text
);
create index if not exists pagos_proveedor_idx on public.pagos (proveedor_id) where anulado_en is null;
create index if not exists pagos_cuenta_idx on public.pagos (cuenta_id, fecha) where anulado_en is null;
create index if not exists pagos_fudo_idx on public.pagos (fudo_payment_id) where fudo_payment_id is not null;

alter table public.pagos enable row level security;
drop policy if exists "pagos_lectura" on public.pagos;
create policy "pagos_lectura" on public.pagos for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')) or (select _tesoreria_ver()));

alter table public.gastos_pagos
  add column if not exists pago_id  uuid references public.pagos(id),
  add column if not exists cheque_id uuid;
-- La NC se aplica en negativo (y G6 revierte con negativos): ya no es «mayor que cero», es «distinto de cero».
alter table public.gastos_pagos drop constraint if exists gastos_pagos_monto_check;
alter table public.gastos_pagos add constraint gastos_pagos_monto_check check (monto <> 0);

-- ---------------------------------------------------------------------------- 2. migrar los pagos viejos
select set_config('app.sin_historial', 'on', true);

insert into public.pagos (id, fecha, proveedor_id, forma_pago, cuenta_id, importe, comprobante_url, origen, fudo_payment_id,
                          registrado_por, created_at, anulado_en, anulado_por, anulado_motivo)
select gp.id, gp.fecha, g.proveedor_id, gp.forma_pago, c.id, gp.monto, gp.comprobante_url, coalesce(gp.origen, 'app'),
       gp.fudo_payment_id, gp.registrado_por, gp.created_at, gp.anulado_en, gp.anulado_por, gp.anulado_motivo
from public.gastos_pagos gp
join public.gastos g on g.id = gp.gasto_id
left join public.cajas c on c.nombre = gp.caja
where gp.pago_id is null;

-- Los índices van antes del update: creados después, en la misma transacción, Postgres no los usa hasta el commit.
create index if not exists gastos_pagos_pago_idx on public.gastos_pagos (pago_id);
create index if not exists gastos_pagos_gasto_idx on public.gastos_pagos (gasto_id);
update public.gastos_pagos set pago_id = id where pago_id is null;
alter table public.gastos_pagos alter column pago_id set not null;

select set_config('app.sin_historial', '', true);

drop trigger if exists pagos_historial on public.pagos;
create trigger pagos_historial after insert or update or delete on public.pagos
  for each row execute function public.historial_registrar();

insert into public.formas_pago (nombre, tipo) values ('Saldo a favor', 'saldo_a_favor')
on conflict (nombre) do update set tipo = excluded.tipo;

alter table public.gastos_recurrentes add column if not exists cuenta_debito_id uuid references public.cajas(id);

-- ---------------------------------------------------------------------------- 3. ayudantes
-- Lo aplicado a un gasto por pagos vivos, en positivo (una NC aplicada también).
create or replace function public._gasto_pagado(p_gasto uuid)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * coalesce((
    select sum(a.monto) from gastos_pagos a join pagos p on p.id = a.pago_id
    where a.gasto_id = g.id and p.anulado_en is null), 0)
  from gastos g where g.id = p_gasto;
$$;

create or replace function public._cuenta_por_nombre(p_nombre text)
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select id from cajas where nombre = btrim(p_nombre);
$$;

-- Qué tipo de cuenta lleva cada forma (lib/gastos/formas.ts, cuentaQuePide).
create or replace function public._forma_cuenta_valida(p_forma_tipo text, p_cuenta_tipo text)
returns boolean
language sql
immutable
as $$
  select coalesce(case p_forma_tipo
    when 'efectivo' then p_cuenta_tipo = 'efectivo'
    when 'transferencia' then p_cuenta_tipo in ('banco', 'mercado_pago', 'otra')
    when 'debito_automatico' then p_cuenta_tipo in ('banco', 'mercado_pago', 'otra')
    when 'cheque_propio' then p_cuenta_tipo = 'banco'
    when 'echeq_propio' then p_cuenta_tipo = 'banco'
    when 'tarjeta' then p_cuenta_tipo = 'tarjeta'
    else false
  end, false);
$$;

create or replace function public._forma_cuenta_texto(p_forma_tipo text)
returns text
language sql
immutable
as $$
  select case p_forma_tipo
    when 'efectivo' then 'efectivo'
    when 'cheque_propio' then 'banco'
    when 'echeq_propio' then 'banco'
    when 'tarjeta' then 'tarjeta'
    else 'banco, Mercado Pago u otra'
  end;
$$;

create or replace function public._puede_pagar()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select es_admin() or tiene_permiso('gastos.pagar');
$$;

-- Un pago con una sola aplicación (pago inicial de un gasto, pagos de FUDO).
create or replace function public._pago_crear(
  p_fecha date, p_proveedor_id uuid, p_forma text, p_cuenta_id uuid, p_importe numeric,
  p_comprobante_url text, p_origen text, p_fudo_payment_id text, p_gasto_id uuid, p_monto numeric
)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_id uuid;
begin
  insert into pagos (fecha, proveedor_id, forma_pago, cuenta_id, importe, comprobante_url, origen, fudo_payment_id)
  values (p_fecha, p_proveedor_id, p_forma, p_cuenta_id, round(p_importe, 2), p_comprobante_url, coalesce(p_origen, 'app'), p_fudo_payment_id)
  returning id into v_id;
  insert into gastos_pagos (pago_id, gasto_id, monto) values (v_id, p_gasto_id, round(p_monto, 2));
  return v_id;
end;
$$;

-- ---------------------------------------------------------------------------- 4. estado, vencimientos, saldo a favor
create or replace function public.gastos_recalcular_estado(p_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_gasto  gastos%rowtype;
  v_pagado numeric;
  v_estado text;
begin
  select * into v_gasto from gastos where id = p_id;
  if not found or v_gasto.estado = 'Anulado' then
    return v_gasto.estado;
  end if;
  v_pagado := _gasto_pagado(p_id);
  v_estado := case
    when v_pagado >= v_gasto.monto then 'Pagado'
    when v_pagado > 0 then 'Parcial'
    else 'Pendiente de pago'
  end;
  if v_estado is distinct from v_gasto.estado then
    update gastos set estado = v_estado where id = p_id;
  end if;
  return v_estado;
end;
$$;

-- Lo pagado se reparte entre los vencimientos en orden de fecha. Sin vencimientos
-- cargados (gastos viejos y de FUDO), uno solo con el vencimiento o la fecha del gasto.
create or replace function public.gastos_vencimientos_saldo(p_gasto uuid)
returns table (nro int, fecha date, importe numeric, pagado numeric, saldo numeric)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_g      gastos%rowtype;
  v_resto  numeric;
  v_ap     numeric;
  v_hay    boolean := false;
  r        record;
begin
  select * into v_g from gastos where id = p_gasto;
  if not found then return; end if;
  v_resto := greatest(_gasto_pagado(p_gasto), 0);
  -- Un gasto cargado sin vencimiento guarda su cuota sin fecha: vence cuando el gasto.
  for r in select v.nro, coalesce(v.fecha, v_g.fecha_vencimiento, v_g.fecha) as fecha, v.importe
           from gastos_vencimientos v where v.gasto_id = p_gasto
           order by coalesce(v.fecha, v_g.fecha_vencimiento, v_g.fecha), v.nro loop
    v_hay := true;
    v_ap := least(r.importe, v_resto);
    v_resto := v_resto - v_ap;
    nro := r.nro; fecha := r.fecha; importe := r.importe; pagado := v_ap; saldo := r.importe - v_ap;
    return next;
  end loop;
  if not v_hay then
    nro := 1; fecha := coalesce(v_g.fecha_vencimiento, v_g.fecha); importe := v_g.monto;
    pagado := least(v_g.monto, v_resto); saldo := v_g.monto - pagado;
    return next;
  end if;
end;
$$;

create or replace function public.proveedores_saldo_favor(p_proveedor uuid)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(sum(p.importe - coalesce((select sum(a.monto) from gastos_pagos a where a.pago_id = p.id), 0)), 0)
  from pagos p
  where p.proveedor_id = p_proveedor and p.anulado_en is null;
$$;

-- ---------------------------------------------------------------------------- 5. registrar y anular
-- p_pago: {fecha, forma, cuenta_id, importe, usar_a_favor, comprobante_url, nota}
-- p_aplicaciones: [{gasto_id, monto}]. Sin montos, se reparte solo: primero las NC
-- (se aplican enteras), después de lo que vence antes a lo que vence después.
create or replace function public.pagos_registrar(p_pago jsonb, p_aplicaciones jsonb)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_fecha    date := nullif(p_pago->>'fecha', '')::date;
  v_forma    formas_pago%rowtype;
  v_cuenta   cajas%rowtype;
  v_importe  numeric := round(coalesce(nullif(p_pago->>'importe', '')::numeric, 0), 2);
  v_afavor   numeric := round(coalesce(nullif(p_pago->>'usar_a_favor', '')::numeric, 0), 2);
  v_ids      uuid[];
  v_prov     uuid;
  v_n        int;
  v_auto     boolean;
  v_disp     numeric;
  v_falta    numeric := 0;
  v_suma     numeric := 0;
  v_positivo boolean := false;
  v_saldo_f  numeric;
  v_id       uuid;
  r          record;
begin
  if not _puede_pagar() then
    raise exception 'No tenés permiso para registrar pagos.';
  end if;
  if v_fecha is null then
    raise exception 'Elegí la fecha del pago.';
  end if;
  select * into v_forma from formas_pago where nombre = btrim(p_pago->>'forma');
  if not found then
    raise exception 'Elegí la forma de pago.';
  end if;
  if v_forma.tipo = 'cta_cte' then
    raise exception 'Cuenta corriente no es una forma de pago: el gasto queda pendiente hasta que se pague.';
  end if;
  if v_forma.tipo = 'cheque_terceros' then
    raise exception 'Los cheques de terceros se pagan desde Cheques.';
  end if;

  select array_agg(distinct (x->>'gasto_id')::uuid) into v_ids from jsonb_array_elements(coalesce(p_aplicaciones, '[]'::jsonb)) x;
  if v_ids is null or cardinality(v_ids) = 0 then
    raise exception 'Elegí al menos un gasto para pagar.';
  end if;
  -- En orden de id, para que dos pagos de los mismos gastos no se traben.
  perform 1 from gastos where id = any(v_ids) order by id for update;
  select count(*), min(proveedor_id::text)::uuid into v_n, v_prov from gastos where id = any(v_ids);
  if v_n <> cardinality(v_ids) then
    raise exception 'No encontramos alguno de los gastos. Recargá la página.';
  end if;
  if cardinality(v_ids) > 1 and (exists (select 1 from gastos where id = any(v_ids) and proveedor_id is null)
                                 or (select count(distinct proveedor_id) from gastos where id = any(v_ids)) > 1) then
    raise exception 'Todos los gastos de un pago tienen que ser del mismo proveedor.';
  end if;
  if exists (select 1 from gastos where id = any(v_ids) and estado = 'Anulado') then
    raise exception 'Uno de los gastos está anulado: no se paga.';
  end if;

  -- Forma y cuenta.
  if v_forma.tipo = 'saldo_a_favor' then
    -- Sin importe, se usa todo el saldo a favor.
    v_afavor := v_afavor + v_importe;
    v_importe := 0;
    if v_afavor = 0 then
      v_afavor := case when v_prov is null then 0 else proveedores_saldo_favor(v_prov) end;
      if v_afavor <= 0 then
        raise exception 'El proveedor no tiene saldo a favor.';
      end if;
    end if;
  else
    if v_importe <= 0 then
      raise exception 'El importe tiene que ser mayor que cero.';
    end if;
    select * into v_cuenta from cajas where id = nullif(p_pago->>'cuenta_id', '')::uuid;
    if not found then
      raise exception 'Elegí de qué cuenta sale la plata.';
    end if;
    if not _forma_cuenta_valida(v_forma.tipo, v_cuenta.tipo) then
      raise exception 'Con % la plata sale de una cuenta de tipo %: % es de tipo %.',
        v_forma.nombre, _forma_cuenta_texto(v_forma.tipo), v_cuenta.nombre, v_cuenta.tipo;
    end if;
  end if;

  -- Saldo a favor.
  if v_afavor < 0 then
    raise exception 'El saldo a favor que se usa no puede ser negativo.';
  end if;
  if v_afavor > 0 then
    v_saldo_f := case when v_prov is null then 0 else proveedores_saldo_favor(v_prov) end;
    if v_saldo_f <= 0 then
      raise exception 'El proveedor no tiene saldo a favor.';
    end if;
    if v_afavor > v_saldo_f then
      raise exception 'El proveedor tiene % a favor: no alcanza para usar %.', _compras_pesos_txt(v_saldo_f), _compras_pesos_txt(v_afavor);
    end if;
  end if;

  -- Aplicaciones.
  create temp table if not exists _aplic (gasto_id uuid, nc boolean, saldo numeric, monto numeric, orden int) on commit drop;
  truncate _aplic;
  insert into _aplic (gasto_id, nc, saldo, monto, orden)
  select g.id, g.comprobante_tipo = 'NC', g.monto - _gasto_pagado(g.id),
         round(nullif(x->>'monto', '')::numeric, 2),
         row_number() over (order by (g.comprobante_tipo = 'NC') desc, coalesce(
           (select min(v.fecha) from gastos_vencimientos_saldo(g.id) v where v.saldo > 0), g.fecha_vencimiento, g.fecha), g.fecha, g.id)
  from jsonb_array_elements(p_aplicaciones) x
  join gastos g on g.id = (x->>'gasto_id')::uuid;

  if exists (select 1 from _aplic where saldo <= 0) then
    raise exception 'Uno de los gastos ya está pagado. Recargá la página para verlo al día.';
  end if;

  if not exists (select 1 from _aplic where not nc) then
    raise exception 'Una nota de crédito no se paga sola: se descuenta al pagarle una factura del proveedor.';
  end if;

  v_auto := not exists (select 1 from _aplic where monto is not null);
  if v_auto then
    v_disp := v_importe + v_afavor;
    for r in select * from _aplic order by orden loop
      if r.nc then
        update _aplic set monto = -r.saldo where gasto_id = r.gasto_id;
        v_disp := v_disp + r.saldo;
      else
        update _aplic set monto = least(r.saldo, greatest(v_disp, 0)) where gasto_id = r.gasto_id;
        v_falta := v_falta + r.saldo;
        v_disp := v_disp - least(r.saldo, greatest(v_disp, 0));
      end if;
    end loop;
    if v_disp > 0.004 then
      raise exception 'El importe supera lo que falta pagar (%).',
        _compras_pesos_txt(v_falta - coalesce((select sum(saldo) from _aplic where nc), 0) - v_afavor);
    end if;
    delete from _aplic where monto = 0;
  else
    for r in select * from _aplic loop
      if r.monto is null then
        raise exception 'Poné cuánto se aplica a cada gasto (o a ninguno, para repartir solo).';
      end if;
      if r.nc and (r.monto >= 0 or -r.monto > r.saldo + 0.004) then
        raise exception 'Una nota de crédito se aplica en negativo y hasta su saldo (%).', _compras_pesos_txt(r.saldo);
      end if;
      if not r.nc and (r.monto <= 0 or r.monto > r.saldo + 0.004) then
        raise exception 'A un gasto se le aplica más de cero y hasta lo que falta pagar (%).', _compras_pesos_txt(r.saldo);
      end if;
    end loop;
    select sum(monto) into v_suma from _aplic;
    if abs(v_suma - (v_importe + v_afavor)) > 0.004 then
      raise exception 'Lo que aplicás (%) no coincide con lo que pagás más el saldo a favor (%).',
        _compras_pesos_txt(v_suma), _compras_pesos_txt(v_importe + v_afavor);
    end if;
  end if;

  select bool_or(not nc and monto > 0) into v_positivo from _aplic;
  if not coalesce(v_positivo, false) then
    raise exception 'Elegí al menos un gasto para pagar (una nota de crédito sola no se paga).';
  end if;

  insert into pagos (fecha, proveedor_id, forma_pago, cuenta_id, importe, comprobante_url, nota, origen)
  values (v_fecha, v_prov, v_forma.nombre, case when v_forma.tipo = 'saldo_a_favor' then null else v_cuenta.id end, v_importe,
          nullif(btrim(p_pago->>'comprobante_url'), ''), nullif(btrim(p_pago->>'nota'), ''), 'app')
  returning id into v_id;
  insert into gastos_pagos (pago_id, gasto_id, monto) select v_id, gasto_id, monto from _aplic;
  for r in select gasto_id from _aplic loop
    perform gastos_recalcular_estado(r.gasto_id);
  end loop;
  return v_id;
end;
$$;

create or replace function public.pagos_anular(p_id uuid, p_motivo text)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_p pagos%rowtype;
  r   record;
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
  perform _motivo(p_motivo);
  update pagos set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo) where id = p_id;
  perform _motivo(null);
  if v_p.proveedor_id is not null and proveedores_saldo_favor(v_p.proveedor_id) < -0.004 then
    raise exception 'Ese pago dejó saldo a favor que ya se usó en otro pago: anulá primero ese.';
  end if;
  for r in select gasto_id from gastos_pagos where pago_id = p_id loop
    perform gastos_recalcular_estado(r.gasto_id);
  end loop;
end;
$$;

-- Las de antes, como envoltorio (las usa la app hasta que se cambie la pantalla).
create or replace function public.gastos_registrar_pago(
  p_id uuid default null, p_fecha_pago date default null, p_forma_pago text default null,
  p_caja text default null, p_comprobante_url text default null, p_monto numeric default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_saldo numeric;
begin
  select monto - _gasto_pagado(id) into v_saldo from gastos where id = p_id;
  if not found then
    raise exception 'No encontramos el gasto. Puede que alguien lo haya eliminado: recargá la página.';
  end if;
  return pagos_registrar(
    jsonb_build_object('fecha', p_fecha_pago, 'forma', p_forma_pago, 'cuenta_id', _cuenta_por_nombre(p_caja),
                       'importe', coalesce(p_monto, v_saldo), 'comprobante_url', p_comprobante_url),
    jsonb_build_array(jsonb_build_object('gasto_id', p_id)));
end;
$$;

create or replace function public.gastos_anular_pago(p_pago_id uuid default null, p_motivo text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform pagos_anular(p_pago_id, coalesce(nullif(btrim(p_motivo), ''), 'Anulado desde el gasto'));
end;
$$;

-- ---------------------------------------------------------------------------- 6. agenda
-- Un renglón por vencimiento con saldo. La NC va en negativo (a favor).
create or replace function public.gastos_agenda()
returns table (
  gasto_id uuid, nro int, vence date, importe numeric, saldo_gasto numeric, es_nc boolean, vencido boolean,
  fecha date, local text, proveedor_id uuid, proveedor text, titulo text, comprobante text, forma_pago text,
  origen text, estado text, debito_cuenta_id uuid, debito_cuenta text
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_hoy date := _hoy_ar();
begin
  if not _puede_pagar() then
    raise exception 'No tenés permiso para ver la agenda de pagos.';
  end if;
  return query
  select g.id, v.nro, v.fecha, (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * v.saldo,
         (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * (g.monto - _gasto_pagado(g.id)),
         g.comprobante_tipo = 'NC',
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
  left join formas_pago fp on fp.nombre = g.forma_pago
  left join cajas cd on cd.id = rc.cuenta_debito_id
  where g.estado in ('Pendiente de pago', 'Parcial') and v.saldo > 0
  order by v.fecha, g.fecha, g.id, v.nro;
end;
$$;

-- Cuenta del débito automático de un gasto que se repite.
create or replace function public.gastos_recurrente_cuenta_debito(p_id uuid, p_cuenta_id uuid)
returns void
language plpgsql
volatile
security definer
set search_path = public
as $$
begin
  if not es_admin() then
    raise exception 'Solo un administrador edita los gastos que se repiten.';
  end if;
  if p_cuenta_id is not null and not exists (select 1 from cajas where id = p_cuenta_id and tipo in ('banco', 'mercado_pago', 'otra')) then
    raise exception 'El débito automático sale de un banco, Mercado Pago u otra cuenta.';
  end if;
  update gastos_recurrentes set cuenta_debito_id = p_cuenta_id, updated_at = now() where id = p_id;
end;
$$;

-- ---------------------------------------------------------------------------- 7. vistas sobre pagos
create or replace view public.v_gastos_pagos as
select p.id,
       a.gasto_id,
       p.fecha,
       a.monto,
       p.forma_pago,
       c.nombre as caja,
       p.comprobante_url,
       p.origen,
       p.fudo_payment_id,
       p.registrado_por,
       p.created_at,
       p.anulado_en,
       p.anulado_por,
       p.anulado_motivo,
       rp.nombre as registrado_por_nombre,
       ap.nombre as anulado_por_nombre,
       p.importe as pago_importe,
       (select count(*) from gastos_pagos x where x.pago_id = p.id) as pago_gastos,
       p.cuenta_id,
       p.nota,
       a.id as aplicacion_id
from gastos_pagos a
join pagos p on p.id = a.pago_id
left join cajas c on c.id = p.cuenta_id
left join profiles rp on rp.id = p.registrado_por
left join profiles ap on ap.id = p.anulado_por
where es_admin() or tiene_permiso('gastos.pagar');

create or replace view public.v_gastos as
select
  g.id, g.fecha, g.local, g.rubro, g.categoria, g.proveedor_id, g.monto, g.forma_pago, g.estado,
  g.observaciones, g.created_at, g.origen, g.fecha_vencimiento,
  g.fudo_id, g.fudo_categoria, g.fudo_proveedor, g.fudo_estado, g.fudo_revisar, g.fudo_sincronizado_en,
  g.recurrente_id, g.periodo, g.a_confirmar,
  pr.nombre as proveedor_nombre,
  pc.nombre as creado_por_nombre,
  f.id as factura_id,
  f.numero as factura_numero,
  ped.numero as factura_pedido_numero,
  -- G5: lo aplicado por pagos vivos; una NC aplicada cuenta en positivo.
  (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * coalesce(pg.pagado, 0) as pagado,
  greatest(g.monto - (case when g.comprobante_tipo = 'NC' then -1 else 1 end) * coalesce(pg.pagado, 0), 0) as saldo,
  coalesce(pg.pagos, 0) as pagos,
  coalesce(adj.adjuntos, 0) as adjuntos,
  (g.estado in ('Pendiente de pago', 'Parcial') and g.fecha_vencimiento < current_date
    and g.comprobante_tipo is distinct from 'NC') as vencido,
  up.fecha as fecha_pago,
  up.caja,
  up.comprobante_url,
  up.forma_pago as ultimo_pago_forma,
  pp.nombre as pagado_por_nombre,
  g.fudo_descripcion,
  g.cuenta,
  cu.nombre as cuenta_nombre,
  cu.uso_gastos,
  g.cuenta_automatica,
  g.comprobante_tipo, g.comprobante_numero, g.comprobante_motivo, g.sin_proveedor_motivo,
  g.neto, g.iva_21, g.iva_10_5, g.iva_27, g.percep_iva, g.percep_iibb, g.otros_impuestos,
  g.anulado_en, g.anulado_motivo, pa.nombre as anulado_por_nombre, g.en_espera,
  case when g.comprobante_tipo = 'NC' then -1 else 1 end as signo,
  coalesce(co.costo, 0) as costo,
  coalesce(rep.reparto, '[]'::jsonb) as reparto,
  coalesce(ven.vencimientos, '[]'::jsonb) as vencimientos
from gastos g
left join plan_cuentas cu on cu.codigo = g.cuenta
left join proveedores pr on pr.id = g.proveedor_id
left join profiles pc on pc.id = g.created_by
left join profiles pa on pa.id = g.anulado_por
left join compras_facturas f on f.gasto_id = g.id
left join compras_pedidos ped on ped.id = f.pedido_id
left join lateral (
  select sum(a.monto) as pagado, count(*) as pagos
  from gastos_pagos a join pagos p on p.id = a.pago_id
  where a.gasto_id = g.id and p.anulado_en is null
) pg on true
left join lateral (
  select p.fecha, c.nombre as caja, p.comprobante_url, p.forma_pago, p.registrado_por
  from gastos_pagos a join pagos p on p.id = a.pago_id left join cajas c on c.id = p.cuenta_id
  where a.gasto_id = g.id and p.anulado_en is null
  order by p.fecha desc, p.created_at desc limit 1
) up on true
left join profiles pp on pp.id = up.registrado_por
left join lateral (
  select count(*) as adjuntos from gastos_adjuntos a where a.gasto_id = g.id
) adj on true
left join lateral (
  select sum(c.costo) as costo from v_gastos_costo_unidad c where c.gasto_id = g.id
) co on true
left join lateral (
  select jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) order by r.unidad) as reparto
  from gastos_reparto r where r.gasto_id = g.id
) rep on true
left join lateral (
  select jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) order by v.nro) as vencimientos
  from gastos_vencimientos v where v.gasto_id = g.id
) ven on true
where es_admin();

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
  select a.cuenta_id, a.fecha, 2, 'ajuste', 'ajustes_saldo', a.id, 'Ajuste · ' || a.motivo, a.diferencia, a.created_at
  from ajustes_saldo a
  where a.anulado_en is null
)
select d.*
from docs d
join cajas c on c.id = d.cuenta_id
where c.saldo_inicial is not null and d.fecha >= c.saldo_inicial_fecha;

create or replace function public.cuentas_pagos_sin_cuenta()
returns table (
  pago_id uuid, gasto_id uuid, fecha date, monto numeric, forma_pago text, cuenta text, cuenta_id uuid,
  local text, proveedor text, motivo text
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
  select p.id, ap.gasto_id, p.fecha, p.importe, p.forma_pago, c.nombre, c.id, ap.local,
         coalesce(pr.nombre, ap.fudo_prov, 'sin proveedor'),
         case when f.tipo is null then 'La forma «' || coalesce(p.forma_pago, '—') || '» no está en Formas de pago'
              else 'Pago con ' || p.forma_pago || ' en una cuenta de tipo ' || c.tipo end
  from pagos p
  join cajas c on c.id = p.cuenta_id
  left join proveedores pr on pr.id = p.proveedor_id
  left join formas_pago f on f.nombre = p.forma_pago
  left join lateral (
    select a.gasto_id, g.local, nullif(g.fudo_proveedor, '') as fudo_prov
    from gastos_pagos a join gastos g on g.id = a.gasto_id where a.pago_id = p.id order by g.fecha limit 1
  ) ap on true
  where p.anulado_en is null
    and c.saldo_inicial is not null
    and p.fecha >= c.saldo_inicial_fecha
    and coalesce(f.tipo, '') not in ('cheque_propio', 'echeq_propio', 'cheque_terceros', 'cta_cte', 'saldo_a_favor')
    and not _forma_mueve_cuenta(f.tipo, c.tipo)
  order by p.fecha desc, p.created_at desc;
end;
$$;

-- Aplicaciones: una NC solo en negativo; un gasto, en positivo (salvo la reversión de un cheque, G6).
create or replace function public._gastos_pago_no_a_nc()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if exists (select 1 from gastos where id = new.gasto_id and comprobante_tipo = 'NC') then
    if new.monto >= 0 then
      raise exception 'Una nota de crédito no se paga: es plata a favor con el proveedor y se descuenta al pagarle una factura.';
    end if;
  elsif new.monto <= 0 and new.cheque_id is null then
    raise exception 'Lo que se aplica a un gasto tiene que ser mayor que cero.';
  end if;
  return new;
end;
$$;

-- Cuentas para elegir al pagar, con la fecha de su último ajuste (aviso de G5: un pago
-- con fecha anterior a un ajuste cambia el saldo desde esa fecha).
create or replace function public.cuentas_para_pagar()
returns table (id uuid, nombre text, tipo text, unidad text, ultimo_ajuste date)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not (_puede_pagar() or _tesoreria_ver()) then
    raise exception 'No tenés permiso para registrar pagos.';
  end if;
  return query
  select c.id, c.nombre, c.tipo, c.unidad,
         (select max(a.fecha) from ajustes_saldo a where a.cuenta_id = c.id and a.anulado_en is null)
  from cajas c
  where coalesce(c.activo, true)
  order by c.nombre;
end;
$$;

-- ---------------------------------------------------------------------------- funciones parcheadas (cuerpo de dev + G5)
CREATE OR REPLACE FUNCTION public.gastos_guardar(p_id uuid DEFAULT NULL::uuid, p_fecha date DEFAULT NULL::date, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_forma_pago text DEFAULT NULL::text, p_observaciones text DEFAULT NULL::text, p_pago jsonb DEFAULT NULL::jsonb, p_fecha_vencimiento date DEFAULT NULL::date, p_comprobante jsonb DEFAULT NULL::jsonb, p_sin_proveedor_motivo text DEFAULT NULL::text, p_periodo text DEFAULT NULL::text, p_reparto jsonb DEFAULT NULL::jsonb, p_vencimientos jsonb DEFAULT NULL::jsonb, p_motivo text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gasto   gastos%rowtype;
  v_factura compras_facturas%rowtype;
  v_id      uuid;
  v_monto   numeric := round(p_monto, 2);
  v_pagado  numeric;
  v_cuenta  text := nullif(btrim(p_cuenta), '');
  v_c       jsonb := coalesce(p_comprobante, '{}'::jsonb);
  v_tipo    text := nullif(btrim(v_c->>'tipo'), '');
  v_numero  text := _comprobante_normalizar(v_c->>'numero');
  v_cmotivo text := nullif(btrim(v_c->>'motivo'), '');
  v_neto    numeric := round(nullif(v_c->>'neto', '')::numeric, 2);
  v_i21     numeric := round(nullif(v_c->>'iva_21', '')::numeric, 2);
  v_i105    numeric := round(nullif(v_c->>'iva_10_5', '')::numeric, 2);
  v_i27     numeric := round(nullif(v_c->>'iva_27', '')::numeric, 2);
  v_piva    numeric := round(nullif(v_c->>'percep_iva', '')::numeric, 2);
  v_piibb   numeric := round(nullif(v_c->>'percep_iibb', '')::numeric, 2);
  v_otros   numeric := round(nullif(v_c->>'otros', '')::numeric, 2);
  v_spmot   text := nullif(btrim(p_sin_proveedor_motivo), '');
  v_periodo text := nullif(btrim(p_periodo), '');
  v_suma    numeric;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede cargar gastos.';
  end if;
  if p_fecha is null then
    raise exception 'Elegí la fecha del gasto.';
  end if;
  if nullif(btrim(p_local), '') is null then
    raise exception 'Elegí el local al que corresponde el gasto.';
  end if;
  if v_monto is null or v_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a 0.';
  end if;
  if nullif(btrim(p_forma_pago), '') is null then
    raise exception 'Elegí la forma de pago.';
  end if;
  if v_periodo is not null and v_periodo !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    raise exception 'El período va como AAAA-MM (por ejemplo 2026-10).';
  end if;

  -- Comprobante (si viene; en el alta manual es obligatorio, más abajo).
  if p_comprobante is not null then
    if v_tipo is null or v_tipo not in ('A', 'B', 'C', 'NC', 'ticket', 'sin_factura') then
      raise exception 'Elegí el tipo de comprobante.';
    end if;
    if v_tipo in ('A', 'B', 'C', 'NC') and v_numero is null then
      raise exception 'Falta el número del comprobante.';
    end if;
    if v_tipo = 'sin_factura' and v_cmotivo is null then
      raise exception 'Contá por qué no hay factura.';
    end if;
    if v_tipo not in ('A', 'NC') or v_neto is null then
      v_neto := null; v_i21 := null; v_i105 := null; v_i27 := null; v_piva := null; v_piibb := null; v_otros := null;
    else
      v_suma := v_neto + coalesce(v_i21, 0) + coalesce(v_i105, 0) + coalesce(v_i27, 0) + coalesce(v_piva, 0)
                + coalesce(v_piibb, 0) + coalesce(v_otros, 0);
      if v_suma <> v_monto then
        raise exception 'El neto, el IVA y los impuestos suman %, y el monto es %.', _compras_pesos_txt(v_suma), _compras_pesos_txt(v_monto);
      end if;
    end if;
    if v_tipo <> 'sin_factura' then v_cmotivo := null; end if;
  end if;

  if p_proveedor_id is not null then
    v_spmot := null;
  end if;

  -- Alta
  if p_id is null then
    if v_cuenta is null then
      raise exception 'Elegí la cuenta del gasto.';
    end if;
    if p_comprobante is null then
      raise exception 'Elegí el tipo de comprobante.';
    end if;
    if p_proveedor_id is null and v_spmot is null then
      raise exception 'Elegí el proveedor, o marcá «Sin proveedor» y contá por qué.';
    end if;
    if not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
      raise exception 'Ese local no está en la lista de locales. Recargá la página y elegí de nuevo.';
    end if;
    if p_pago is not null and (
      nullif(p_pago->>'fecha_pago', '') is null or nullif(btrim(p_pago->>'caja'), '') is null
    ) then
      raise exception 'Para cargarlo como pagado, elegí la fecha de pago y la caja.';
    end if;

    insert into gastos (fecha, local, cuenta, proveedor_id, monto, forma_pago, estado, observaciones,
                        created_by, fecha_vencimiento, origen, periodo,
                        comprobante_tipo, comprobante_numero, comprobante_motivo, sin_proveedor_motivo,
                        neto, iva_21, iva_10_5, iva_27, percep_iva, percep_iibb, otros_impuestos)
    values (
      p_fecha, btrim(p_local), v_cuenta, p_proveedor_id, v_monto,
      btrim(p_forma_pago), 'Pendiente de pago', nullif(btrim(p_observaciones), ''), auth.uid(),
      p_fecha_vencimiento, 'manual', coalesce(v_periodo, to_char(p_fecha, 'YYYY-MM')),
      v_tipo, v_numero, v_cmotivo, v_spmot,
      v_neto, v_i21, v_i105, v_i27, v_piva, v_piibb, v_otros
    )
    returning id into v_id;

    perform _gastos_reparto_guardar(v_id, btrim(p_local), v_monto, p_reparto);
    perform _gastos_vencimientos_guardar(v_id, v_monto,
      coalesce(p_vencimientos, _gastos_vencimientos_por_plazo(p_proveedor_id, p_fecha, v_monto, p_fecha_vencimiento)));

    if p_pago is not null then
      -- G5: el pago es un documento con su aplicación. La cuenta viene por id o por el nombre de la caja.
      perform _pago_crear((p_pago->>'fecha_pago')::date, p_proveedor_id, btrim(p_forma_pago),
              coalesce(nullif(p_pago->>'cuenta_id', '')::uuid, _cuenta_por_nombre(p_pago->>'caja')), v_monto,
              nullif(btrim(p_pago->>'comprobante_url'), ''), 'app', null, v_id, v_monto);
      perform gastos_recalcular_estado(v_id);
    end if;
    return v_id;
  end if;

  -- Edición
  select * into v_gasto from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Puede que alguien lo haya eliminado: recargá la página.';
  end if;
  if v_gasto.estado = 'Anulado' then
    raise exception 'Este gasto está anulado: no se edita.';
  end if;
  -- Un gasto de Fudo se clasifica en la app (o queda sin clasificar); el resto lo manda Fudo.
  if v_gasto.origen = 'fudo' then
    if v_monto <> v_gasto.monto or p_proveedor_id is distinct from v_gasto.proveedor_id
       or p_fecha <> v_gasto.fecha or btrim(p_local) <> v_gasto.local then
      raise exception 'Este gasto viene de Fudo: el monto, la fecha, el local y el proveedor se corrigen en Fudo.';
    end if;
  else
    if v_cuenta is null then
      raise exception 'Elegí la cuenta del gasto.';
    end if;
    -- Los que ya se cargaron con el modelo nuevo siguen pidiendo proveedor o motivo.
    if (v_gasto.comprobante_tipo is not null or p_comprobante is not null)
       and v_gasto.origen in ('manual', 'recurrente') and p_proveedor_id is null and v_spmot is null then
      raise exception 'Elegí el proveedor, o marcá «Sin proveedor» y contá por qué.';
    end if;
  end if;

  select * into v_factura from compras_facturas where gasto_id = v_gasto.id;
  if found and (v_monto <> v_gasto.monto or p_proveedor_id is distinct from v_gasto.proveedor_id) then
    raise exception 'Este gasto salió de la factura %: el monto y el proveedor se corrigen en la factura.', v_factura.numero;
  end if;

  if btrim(p_local) <> v_gasto.local
     and not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
    raise exception 'Ese local no está en la lista de locales. Recargá la página y elegí de nuevo.';
  end if;

  v_pagado := _gasto_pagado(v_gasto.id);
  if v_monto < v_pagado then
    raise exception 'Ya se pagaron % de este gasto: el monto no puede ser menor. Si un pago está mal, anulalo primero.',
      _compras_pesos_txt(v_pagado);
  end if;
  if v_pagado > 0 then
    if nullif(btrim(p_motivo), '') is null then
      raise exception 'Este gasto ya tiene pagos: contá por qué lo cambiás.';
    end if;
    perform _motivo(p_motivo);
  end if;
  if p_vencimientos is null and v_monto <> v_gasto.monto
     and (select count(*) from gastos_vencimientos where gasto_id = v_gasto.id) > 1 then
    raise exception 'Cambió el monto: revisá los vencimientos para que sumen el total.';
  end if;

  update gastos
    set fecha = p_fecha,
        local = btrim(p_local),
        cuenta = v_cuenta,
        proveedor_id = p_proveedor_id,
        monto = v_monto,
        forma_pago = btrim(p_forma_pago),
        observaciones = nullif(btrim(p_observaciones), ''),
        fecha_vencimiento = case when p_vencimientos is null then p_fecha_vencimiento else fecha_vencimiento end,
        a_confirmar = false,
        periodo = coalesce(v_periodo, periodo, to_char(p_fecha, 'YYYY-MM')),
        sin_proveedor_motivo = v_spmot,
        comprobante_tipo = case when p_comprobante is null then comprobante_tipo else v_tipo end,
        comprobante_numero = case when p_comprobante is null then comprobante_numero else v_numero end,
        comprobante_motivo = case when p_comprobante is null then comprobante_motivo else v_cmotivo end,
        neto = case when p_comprobante is null then neto else v_neto end,
        iva_21 = case when p_comprobante is null then iva_21 else v_i21 end,
        iva_10_5 = case when p_comprobante is null then iva_10_5 else v_i105 end,
        iva_27 = case when p_comprobante is null then iva_27 else v_i27 end,
        percep_iva = case when p_comprobante is null then percep_iva else v_piva end,
        percep_iibb = case when p_comprobante is null then percep_iibb else v_piibb end,
        otros_impuestos = case when p_comprobante is null then otros_impuestos else v_otros end
    where id = v_gasto.id;

  if p_reparto is not null then
    perform _gastos_reparto_guardar(v_gasto.id, btrim(p_local), v_monto, p_reparto);
  end if;
  if p_vencimientos is not null then
    perform _gastos_vencimientos_guardar(v_gasto.id, v_monto, p_vencimientos);
  end if;

  perform gastos_recalcular_estado(v_gasto.id);
  perform _motivo(null);
  return v_gasto.id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_fudo_aplicar(p_local text DEFAULT NULL::text, p_items jsonb DEFAULT '[]'::jsonb, p_completo boolean DEFAULT false, p_origen text DEFAULT 'boton'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_caja      text;
  v_it        jsonb;
  v_pago      jsonb;
  v_g         gastos%rowtype;
  v_ids       text[] := '{}';
  v_pagos_ids text[];
  v_app       int;
  v_pagado    numeric;
  v_monto     numeric;
  v_fecha     date;
  v_nuevos    int := 0;
  v_cambiados int := 0;
  v_pagos     int := 0;
  v_anulados  int := 0;
  v_revisar   int := 0;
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

  -- Una sincronización por sucursal a la vez.
  perform pg_advisory_xact_lock(hashtext('gastos_fudo:' || p_local));

  for v_it in select * from jsonb_array_elements(p_items) loop
    continue when nullif(v_it->>'fudo_id', '') is null;
    v_ids := v_ids || (v_it->>'fudo_id');
    v_monto := round(coalesce((v_it->>'monto')::numeric, 0), 2);
    v_fecha := coalesce((v_it->>'fecha')::date, current_date);

    select * into v_g from gastos where local = p_local and fudo_id = v_it->>'fudo_id' for update;

    if not found then
      -- Uno cancelado que la app nunca vio no se trae.
      continue when coalesce((v_it->>'cancelado')::boolean, false) or v_monto <= 0;
      insert into gastos (fecha, local, monto, forma_pago, estado, origen, fudo_id, fudo_descripcion, fudo_categoria,
                          fudo_proveedor, fudo_estado, fudo_sincronizado_en, fecha_vencimiento)
      values (v_fecha, p_local, v_monto, coalesce(nullif(v_it->>'forma', ''), 'Cta. Cte.'), 'Pendiente de pago', 'fudo',
              v_it->>'fudo_id', nullif(btrim(v_it->>'descripcion'), ''), nullif(btrim(v_it->>'categoria'), ''),
              nullif(btrim(v_it->>'proveedor'), ''), v_it->>'estado', now(), (v_it->>'vencimiento')::date)
      returning * into v_g;
      v_nuevos := v_nuevos + 1;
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
            fecha = v_fecha,
            fudo_descripcion = nullif(btrim(v_it->>'descripcion'), ''),
            fudo_categoria = nullif(btrim(v_it->>'categoria'), ''),
            fudo_proveedor = nullif(btrim(v_it->>'proveedor'), ''),
            fudo_estado = v_it->>'estado',
            fudo_sincronizado_en = now(),
            -- El vencimiento de Fudo entra solo si en la app no se cargó uno.
            fecha_vencimiento = coalesce(fecha_vencimiento, (v_it->>'vencimiento')::date)
        where id = v_g.id
        returning * into v_g;
    end if;

    select count(*) into v_app from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app';

    if coalesce((v_it->>'cancelado')::boolean, false) then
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
      v_pagos_ids := '{}';
      for v_pago in select * from jsonb_array_elements(coalesce(v_it->'pagos', '[]'::jsonb)) loop
        continue when nullif(v_pago->>'id', '') is null or coalesce((v_pago->>'monto')::numeric, 0) <= 0;
        v_pagos_ids := v_pagos_ids || (v_pago->>'id');
        if not exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null) then
          perform _pago_crear(coalesce((v_pago->>'fecha')::date, v_g.fecha), v_g.proveedor_id,
                  coalesce(nullif(v_pago->>'forma', ''), 'Fudo'), _cuenta_por_nombre(v_caja),
                  round((v_pago->>'monto')::numeric, 2), null, 'fudo', v_pago->>'id', v_g.id, round((v_pago->>'monto')::numeric, 2));
          v_pagos := v_pagos + 1;
        else
          -- Corrige la fecha si cambió (A1: antes se guardaba un día antes).
          update pagos p
            set fecha = coalesce((v_pago->>'fecha')::date, v_g.fecha)
            from gastos_pagos a
            where a.pago_id = p.id and a.gasto_id = v_g.id and p.fudo_payment_id = v_pago->>'id' and p.anulado_en is null
              and p.fecha is distinct from coalesce((v_pago->>'fecha')::date, v_g.fecha);
          if found then
            v_pagos := v_pagos + 1;
          end if;
        end if;
      end loop;
      update pagos p
        set anulado_en = now(), anulado_motivo = 'Ya no figura en Fudo.'
        from gastos_pagos a
        where a.pago_id = p.id and a.gasto_id = v_g.id and p.origen = 'fudo' and p.anulado_en is null
          and not (p.fudo_payment_id = any(v_pagos_ids));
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
      if exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_g.id and p.anulado_en is null and p.origen = 'app') then
        if not v_g.fudo_revisar then
          update gastos set fudo_revisar = true, fudo_estado = 'NO_FIGURA' where id = v_g.id;
          v_revisar := v_revisar + 1;
        end if;
      else
        update gastos set estado = 'Anulado', fudo_estado = 'NO_FIGURA' where id = v_g.id;
        v_anulados := v_anulados + 1;
      end if;
    end loop;
  end if;

  v_res := jsonb_build_object('leidos', jsonb_array_length(p_items), 'nuevos', v_nuevos, 'cambiados', v_cambiados,
                              'pagos', v_pagos, 'anulados', v_anulados, 'revisar', v_revisar, 'completo', p_completo);
  insert into gastos_fudo_sync (local, origen, ok, resumen, ejecutado_por)
  values (p_local, coalesce(p_origen, 'boton'), true, v_res, auth.uid());
  return v_res;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_anular(p_id uuid DEFAULT NULL::uuid, p_motivo text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gasto   gastos%rowtype;
  v_factura compras_facturas%rowtype;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede anular gastos.';
  end if;
  if nullif(btrim(p_motivo), '') is null then
    raise exception 'Contá por qué se anula el gasto.';
  end if;
  select * into v_gasto from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Recargá la página.';
  end if;
  if v_gasto.estado = 'Anulado' then
    return;
  end if;
  select * into v_factura from compras_facturas where gasto_id = v_gasto.id;
  if found then
    raise exception 'Este gasto salió de la factura %: no se anula desde acá. Si la factura está mal, anulala.', v_factura.numero;
  end if;
  if v_gasto.origen = 'fudo' then
    raise exception 'Este gasto viene de Fudo: no se anula desde acá. Si está mal, se anula en Fudo.';
  end if;
  if exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = v_gasto.id and p.anulado_en is null) then
    raise exception 'Este gasto tiene pagos registrados: anulalos antes de anular el gasto.';
  end if;
  perform _motivo(p_motivo);
  update gastos
    set estado = 'Anulado', anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = btrim(p_motivo), a_confirmar = false
    where id = v_gasto.id;
  perform _motivo(null);
end;
$function$;

CREATE OR REPLACE FUNCTION public._gastos_no_pasar_a_nc_con_pagos()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.comprobante_tipo = 'NC' and old.comprobante_tipo is distinct from 'NC'
     and exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = new.id and p.anulado_en is null) then
    raise exception 'Este gasto tiene pagos: anulalos antes de pasarlo a nota de crédito.';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.cuentas_guardar(p_id uuid DEFAULT NULL::uuid, p_datos jsonb DEFAULT '{}'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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


-- ---------------------------------------------------------------------------- 8. gastos_pagos queda solo con las aplicaciones
drop index if exists public.idx_gastos_pagos_gasto;
drop index if exists public.idx_gastos_pagos_fecha;
alter table public.gastos_pagos
  drop column if exists fecha,
  drop column if exists forma_pago,
  drop column if exists caja,
  drop column if exists comprobante_url,
  drop column if exists origen,
  drop column if exists fudo_payment_id,
  drop column if exists registrado_por,
  drop column if exists anulado_en,
  drop column if exists anulado_por,
  drop column if exists anulado_motivo;

-- ---------------------------------------------------------------------------- 9. permisos
revoke all on function public.pagos_registrar(jsonb, jsonb) from public, anon;
revoke all on function public.pagos_anular(uuid, text) from public, anon;
revoke all on function public.proveedores_saldo_favor(uuid) from public, anon;
revoke all on function public.gastos_vencimientos_saldo(uuid) from public, anon;
revoke all on function public.gastos_agenda() from public, anon;
revoke all on function public.gastos_recurrente_cuenta_debito(uuid, uuid) from public, anon;
revoke all on function public.cuentas_para_pagar() from public, anon;
revoke all on function public._pago_crear(date, uuid, text, uuid, numeric, text, text, text, uuid, numeric) from public, anon, authenticated;
revoke all on function public._gasto_pagado(uuid) from public, anon, authenticated;

-- Estadísticas al día después de la carga de los pagos viejos.
analyze public.pagos;
analyze public.gastos_pagos;
