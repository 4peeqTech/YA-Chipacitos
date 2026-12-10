-- ============================================================================
-- Gastos G6 (2026-12-10): cheques propios (y E-Cheq) y de terceros. Épica Gastos y pagos.
--
-- - cheques (nueva). Propios: entregado → debitado | rechazado | anulado.
--   Terceros: en_cartera → endosado | depositado | rechazado | anulado.
-- - pagos_registrar: «Cheque» y «E-Cheq» cargan cheques nuevos (el importe es su
--   suma, no mueven la cuenta hasta el débito); «Cheque de terceros» endosa
--   cheques de la cartera y el sobrante queda a favor del proveedor.
-- - pagos_anular: los propios entregados quedan anulados, los de terceros
--   endosados vuelven a la cartera. Un pago con un cheque debitado no se anula.
-- - cheques_marcar: debitar, depositar, rechazar y anular. El rechazo de un
--   cheque entregado o endosado revierte solo su importe: primero se come el
--   sobrante que dejó el pago y el resto vuelve a los gastos con aplicaciones
--   negativas (cheque_id), de lo que vence después a lo que vence antes.
-- - saldo a favor = Σ (importe del pago − sus cheques rechazados − sus aplicaciones).
-- - v_cuentas_movimientos: resta los propios debitados (en la fecha del débito)
--   y suma los de terceros depositados (y los resta si se rechazan, en la fecha
--   del rechazo).
-- - Un pago con cheque solo se crea desde pagos_registrar (no «Ya está pagado»).
-- - cheques_cartera_cargar: provisorio hasta G7 (Registrar cobro).
-- Solo agrega (la tabla y las funciones de antes siguen andando): se puede aplicar antes del merge.
-- Down: docs/gastos/down/20261210140000_gastos_cheques.sql
-- ============================================================================

-- ---------------------------------------------------------------------------- 1. cheques
create table if not exists public.cheques (
  id                  uuid primary key default gen_random_uuid(),
  tipo                text not null check (tipo in ('propio', 'echeq_propio', 'terceros', 'echeq_terceros')),
  numero              text not null check (btrim(numero) <> ''),
  banco               text,
  -- Cuenta emisora (propios).
  cuenta_id           uuid references public.cajas(id),
  librador            text,
  cuit_librador       text,
  importe             numeric(14, 2) not null check (importe > 0),
  fecha_emision       date,
  fecha_cobro         date not null,
  estado              text not null,
  -- G7: el cobro en el que entró a la cartera.
  cobro_id            uuid,
  pago_id             uuid references public.pagos(id),
  deposito_cuenta_id  uuid references public.cajas(id),
  deposito_fecha      date,
  debito_fecha        date,
  rechazo_fecha       date,
  rechazo_motivo      text,
  anulado_motivo      text,
  nota                text,
  registrado_por      uuid default auth.uid(),
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint cheques_estado_check check (
    case when tipo in ('propio', 'echeq_propio')
      then estado in ('entregado', 'debitado', 'rechazado', 'anulado') and cuenta_id is not null and pago_id is not null
      else estado in ('en_cartera', 'endosado', 'depositado', 'rechazado', 'anulado')
    end),
  constraint cheques_datos_check check (
    (estado <> 'debitado' or debito_fecha is not null)
    and (estado <> 'endosado' or pago_id is not null)
    and (estado <> 'depositado' or (deposito_cuenta_id is not null and deposito_fecha is not null))
    and (estado <> 'rechazado' or rechazo_fecha is not null)
    and (fecha_emision is null or fecha_cobro >= fecha_emision))
);
create index if not exists cheques_pago_idx on public.cheques (pago_id) where pago_id is not null;
create index if not exists cheques_estado_idx on public.cheques (estado, fecha_cobro);
create index if not exists cheques_cuenta_idx on public.cheques (cuenta_id, debito_fecha) where estado = 'debitado';
create index if not exists cheques_deposito_idx on public.cheques (deposito_cuenta_id, deposito_fecha) where deposito_cuenta_id is not null;
-- Un número por cuenta emisora (el de un cheque anulado se puede volver a usar).
create unique index if not exists cheques_propio_numero_key on public.cheques (cuenta_id, btrim(numero))
  where tipo in ('propio', 'echeq_propio') and estado <> 'anulado';

alter table public.cheques enable row level security;
drop policy if exists "cheques_lectura" on public.cheques;
create policy "cheques_lectura" on public.cheques for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')) or (select _tesoreria_ver()));

drop trigger if exists cheques_historial on public.cheques;
create trigger cheques_historial after insert or update or delete on public.cheques
  for each row execute function public.historial_registrar();

-- La aplicación negativa de un rechazo apunta a su cheque.
alter table public.gastos_pagos drop constraint if exists gastos_pagos_cheque_fk;
alter table public.gastos_pagos add constraint gastos_pagos_cheque_fk foreign key (cheque_id) references public.cheques(id);
create index if not exists gastos_pagos_cheque_idx on public.gastos_pagos (cheque_id) where cheque_id is not null;
-- Un gasto una vez por pago; la reversión de un cheque es una fila más (una por cheque).
alter table public.gastos_pagos drop constraint if exists gastos_pagos_pago_gasto_key;
create unique index if not exists gastos_pagos_pago_gasto_key on public.gastos_pagos (pago_id, gasto_id) where cheque_id is null;
create unique index if not exists gastos_pagos_pago_gasto_cheque_key on public.gastos_pagos (pago_id, gasto_id, cheque_id) where cheque_id is not null;

insert into public.formas_pago (nombre, tipo) values ('Cheque de terceros', 'cheque_terceros')
on conflict (nombre) do update set tipo = excluded.tipo;

-- ---------------------------------------------------------------------------- 2. ayudantes
create or replace function public._cheque_tipo_texto(p_tipo text)
returns text
language sql
immutable
as $$
  select case when p_tipo in ('echeq_propio', 'echeq_terceros') then 'E-Cheq' else 'Cheque' end;
$$;

create or replace function public._cheque_estado_texto(p_estado text)
returns text
language sql
immutable
as $$
  select case p_estado
    when 'en_cartera' then 'en la cartera'
    else replace(p_estado, '_', ' ')
  end;
$$;

-- Lo que un pago tiene en cheques rechazados: ya no cuenta como pagado.
create or replace function public._pago_rechazado(p_pago uuid)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(sum(importe), 0) from cheques where pago_id = p_pago and estado = 'rechazado';
$$;

-- Lo que sobra de un pago (queda a favor del proveedor).
create or replace function public._pago_sobrante(p_pago uuid)
returns numeric
language sql
stable
security definer
set search_path = public
as $$
  select p.importe - _pago_rechazado(p.id) - coalesce((select sum(a.monto) from gastos_pagos a where a.pago_id = p.id), 0)
  from pagos p where p.id = p_pago;
$$;

create or replace function public.proveedores_saldo_favor(p_proveedor uuid)
returns numeric
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not (_puede_pagar() or tiene_permiso('gastos.anular') or _tesoreria_ver()) then
    raise exception 'No tenés permiso para ver el saldo a favor de los proveedores.';
  end if;
  return coalesce((
    select sum(_pago_sobrante(p.id))
    from pagos p
    where p.proveedor_id = p_proveedor and p.anulado_en is null), 0);
end;
$$;

-- Un pago con cheque se crea solo desde pagos_registrar, que carga sus cheques.
create or replace function public._pagos_cheque_por_registrar()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.origen = 'app'
     and coalesce(current_setting('app.pago_cheques', true), '') <> 'on'
     and exists (select 1 from formas_pago where nombre = new.forma_pago and tipo in ('cheque_propio', 'echeq_propio', 'cheque_terceros')) then
    raise exception 'Con «%» se paga desde Registrar pago, cargando los cheques: cargá el gasto pendiente y pagalo desde la Agenda de pagos.', new.forma_pago;
  end if;
  return new;
end;
$$;

drop trigger if exists pagos_cheque_por_registrar on public.pagos;
create trigger pagos_cheque_por_registrar before insert on public.pagos
  for each row execute function public._pagos_cheque_por_registrar();

-- ---------------------------------------------------------------------------- 3. registrar y anular
-- p_pago: {fecha, forma, cuenta_id, importe, usar_a_favor, comprobante_url, nota,
--          cheques: [{numero, fecha_emision, fecha_cobro, importe}]  (Cheque / E-Cheq)
--          cheque_ids: [uuid]                                        (Cheque de terceros)}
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
  v_cheques  jsonb := coalesce(p_pago->'cheques', '[]'::jsonb);
  v_ch_ids   uuid[];
  v_propio   boolean;
  v_terceros boolean;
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
  v_todo_favor boolean := false;
  v_neto     numeric;
  v_txt      text;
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
  v_propio := v_forma.tipo in ('cheque_propio', 'echeq_propio');
  v_terceros := v_forma.tipo = 'cheque_terceros';

  select array_agg(distinct (x->>'gasto_id')::uuid) into v_ids from jsonb_array_elements(coalesce(p_aplicaciones, '[]'::jsonb)) x;
  if v_ids is null or cardinality(v_ids) = 0 then
    raise exception 'Elegí al menos un gasto para pagar.';
  end if;
  if (select count(*) from jsonb_array_elements(p_aplicaciones)) <> cardinality(v_ids) then
    raise exception 'Un gasto aparece dos veces en el pago: dejalo una sola vez.';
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
  -- Dos pagos del mismo proveedor a la vez no gastan dos veces el mismo saldo a favor.
  if v_prov is not null then
    perform pg_advisory_xact_lock(hashtext('pagos_proveedor:' || v_prov::text));
  end if;

  -- Forma, cuenta y cheques.
  if v_forma.tipo = 'saldo_a_favor' then
    -- Sin importe, se usa todo el saldo a favor.
    v_afavor := v_afavor + v_importe;
    v_importe := 0;
    if v_afavor = 0 then
      v_todo_favor := true;
      v_afavor := case when v_prov is null then 0 else proveedores_saldo_favor(v_prov) end;
      if v_afavor <= 0 then
        raise exception 'El proveedor no tiene saldo a favor.';
      end if;
    end if;
  elsif v_terceros then
    -- Cheques de la cartera: el importe es su suma.
    if jsonb_typeof(p_pago->'cheque_ids') is distinct from 'array' or jsonb_array_length(p_pago->'cheque_ids') = 0 then
      raise exception 'Elegí los cheques de la cartera con los que pagás.';
    end if;
    select array_agg(distinct x::uuid) into v_ch_ids from jsonb_array_elements_text(p_pago->'cheque_ids') x;
    if jsonb_array_length(p_pago->'cheque_ids') <> cardinality(v_ch_ids) then
      raise exception 'Un cheque aparece dos veces en el pago: dejalo una sola vez.';
    end if;
    perform 1 from cheques where id = any(v_ch_ids) order by id for update;
    if (select count(*) from cheques where id = any(v_ch_ids) and tipo in ('terceros', 'echeq_terceros')) <> cardinality(v_ch_ids) then
      raise exception 'No encontramos alguno de los cheques. Recargá la página.';
    end if;
    select numero, estado into r from cheques where id = any(v_ch_ids) and estado <> 'en_cartera' order by numero limit 1;
    if found then
      raise exception 'El cheque N° % ya no está en la cartera (está %). Recargá la página.', r.numero, _cheque_estado_texto(r.estado);
    end if;
    select sum(importe) into v_importe from cheques where id = any(v_ch_ids);
  else
    if v_propio then
      if jsonb_typeof(v_cheques) <> 'array' or jsonb_array_length(v_cheques) = 0 then
        raise exception 'Cargá los cheques que entregás: número, fecha de cobro e importe.';
      end if;
      for r in select x from jsonb_array_elements(v_cheques) x loop
        v_txt := nullif(btrim(r.x->>'numero'), '');
        if v_txt is null then
          raise exception 'Poné el número de cada cheque.';
        end if;
        if coalesce(nullif(r.x->>'importe', '')::numeric, 0) <= 0 then
          raise exception 'El importe del cheque N° % tiene que ser mayor que cero.', v_txt;
        end if;
        if nullif(r.x->>'fecha_cobro', '') is null then
          raise exception 'Poné la fecha de cobro del cheque N° %.', v_txt;
        end if;
        if (r.x->>'fecha_cobro')::date < coalesce(nullif(r.x->>'fecha_emision', '')::date, v_fecha) then
          raise exception 'La fecha de cobro del cheque N° % no puede ser anterior a su emisión.', v_txt;
        end if;
      end loop;
      select btrim(x->>'numero') into v_txt from jsonb_array_elements(v_cheques) x
      group by btrim(x->>'numero') having count(*) > 1 limit 1;
      if v_txt is not null then
        raise exception 'El cheque N° % está dos veces en el pago.', v_txt;
      end if;
      select round(sum((x->>'importe')::numeric), 2) into v_importe from jsonb_array_elements(v_cheques) x;
    end if;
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
    if v_propio then
      select c.numero into v_txt from cheques c
      where c.cuenta_id = v_cuenta.id and c.tipo in ('propio', 'echeq_propio') and c.estado <> 'anulado'
        and btrim(c.numero) in (select btrim(x->>'numero') from jsonb_array_elements(v_cheques) x)
      limit 1;
      if v_txt is not null then
        raise exception 'El cheque N° % de % ya está cargado.', v_txt, v_cuenta.nombre;
      end if;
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
  select g.id, coalesce(g.comprobante_tipo = 'NC', false), g.monto - _gasto_pagado(g.id),
         round(nullif(x->>'monto', '')::numeric, 2),
         row_number() over (order by coalesce(g.comprobante_tipo = 'NC', false) desc, coalesce(
           (select min(v.fecha) from gastos_vencimientos_saldo(g.id) v where v.saldo > 0), g.fecha_vencimiento, g.fecha), g.fecha, g.id)
  from jsonb_array_elements(p_aplicaciones) x
  join gastos g on g.id = (x->>'gasto_id')::uuid;

  if exists (select 1 from _aplic where saldo <= 0) then
    raise exception 'Uno de los gastos ya está pagado. Recargá la página para verlo al día.';
  end if;

  if not exists (select 1 from _aplic where not nc) then
    raise exception 'Una nota de crédito no se paga sola: se descuenta al pagarle una factura del proveedor.';
  end if;

  -- «Saldo a favor» sin importe: solo lo que falta, el resto queda a favor.
  if v_todo_favor then
    v_afavor := least(v_afavor, greatest(coalesce((select sum(case when nc then -saldo else saldo end) from _aplic), 0), 0));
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
      v_neto := v_falta - coalesce((select sum(saldo) from _aplic where nc), 0) - v_afavor;
      if v_neto < 0 then
        raise exception 'Las notas de crédito elegidas superan a las facturas: elegí más facturas o menos notas de crédito.';
      end if;
      -- Con cheques de terceros el sobrante queda a favor del proveedor.
      if not v_terceros then
        raise exception 'El importe supera lo que falta pagar (%).', _compras_pesos_txt(v_neto);
      end if;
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
    if v_terceros and v_suma > v_importe + v_afavor + 0.004 then
      raise exception 'Lo que aplicás (%) supera los cheques% (%).',
        _compras_pesos_txt(v_suma), case when v_afavor > 0 then ' más el saldo a favor' else '' end, _compras_pesos_txt(v_importe + v_afavor);
    end if;
    if not v_terceros and abs(v_suma - (v_importe + v_afavor)) > 0.004 then
      raise exception 'Lo que aplicás (%) no coincide con lo que pagás más el saldo a favor (%).',
        _compras_pesos_txt(v_suma), _compras_pesos_txt(v_importe + v_afavor);
    end if;
  end if;

  select bool_or(not nc and monto > 0) into v_positivo from _aplic;
  if not coalesce(v_positivo, false) then
    raise exception 'Elegí al menos un gasto para pagar (una nota de crédito sola no se paga).';
  end if;

  perform set_config('app.pago_cheques', 'on', true);
  insert into pagos (fecha, proveedor_id, forma_pago, cuenta_id, importe, comprobante_url, nota, origen)
  values (v_fecha, v_prov, v_forma.nombre,
          case when v_forma.tipo = 'saldo_a_favor' or v_terceros then null else v_cuenta.id end, v_importe,
          nullif(btrim(p_pago->>'comprobante_url'), ''), nullif(btrim(p_pago->>'nota'), ''), 'app')
  returning id into v_id;
  perform set_config('app.pago_cheques', '', true);
  insert into gastos_pagos (pago_id, gasto_id, monto) select v_id, gasto_id, monto from _aplic;

  if v_propio then
    insert into cheques (tipo, numero, cuenta_id, banco, importe, fecha_emision, fecha_cobro, estado, pago_id)
    select case when v_forma.tipo = 'echeq_propio' then 'echeq_propio' else 'propio' end,
           btrim(x->>'numero'), v_cuenta.id, coalesce(v_cuenta.banco, v_cuenta.nombre), round((x->>'importe')::numeric, 2),
           coalesce(nullif(x->>'fecha_emision', '')::date, v_fecha), (x->>'fecha_cobro')::date, 'entregado', v_id
    from jsonb_array_elements(v_cheques) x;
  elsif v_terceros then
    update cheques set estado = 'endosado', pago_id = v_id, updated_at = now() where id = any(v_ch_ids);
  end if;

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

-- ---------------------------------------------------------------------------- 4. cheques
-- Provisorio hasta G7 (Registrar cobro): un cheque de terceros a la cartera, sin cobro.
-- p_datos: {tipo (terceros · echeq_terceros), numero, banco, librador, cuit_librador, importe, fecha_emision, fecha_cobro, nota}
create or replace function public.cheques_cartera_cargar(p_datos jsonb)
returns uuid
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_tipo    text := coalesce(nullif(btrim(p_datos->>'tipo'), ''), 'terceros');
  v_numero  text := nullif(btrim(p_datos->>'numero'), '');
  v_banco   text := nullif(btrim(p_datos->>'banco'), '');
  v_importe numeric := round(coalesce(nullif(p_datos->>'importe', '')::numeric, 0), 2);
  v_emision date := nullif(p_datos->>'fecha_emision', '')::date;
  v_cobro   date := nullif(p_datos->>'fecha_cobro', '')::date;
  v_id      uuid;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para cargar cheques a la cartera.';
  end if;
  if v_tipo not in ('terceros', 'echeq_terceros') then
    raise exception 'A la cartera van cheques de terceros.';
  end if;
  if v_numero is null then
    raise exception 'Poné el número del cheque.';
  end if;
  if v_banco is null then
    raise exception 'Poné el banco del cheque.';
  end if;
  if v_importe <= 0 then
    raise exception 'El importe del cheque tiene que ser mayor que cero.';
  end if;
  if v_cobro is null then
    raise exception 'Poné la fecha de cobro del cheque.';
  end if;
  if v_emision is not null and v_cobro < v_emision then
    raise exception 'La fecha de cobro no puede ser anterior a la de emisión.';
  end if;
  if exists (select 1 from cheques where tipo in ('terceros', 'echeq_terceros') and estado <> 'anulado'
             and btrim(numero) = v_numero and lower(btrim(banco)) = lower(v_banco)) then
    raise exception 'El cheque N° % del % ya está cargado.', v_numero, v_banco;
  end if;
  insert into cheques (tipo, numero, banco, librador, cuit_librador, importe, fecha_emision, fecha_cobro, estado, nota)
  values (v_tipo, v_numero, v_banco, nullif(btrim(p_datos->>'librador'), ''), nullif(btrim(p_datos->>'cuit_librador'), ''),
          v_importe, v_emision, v_cobro, 'en_cartera', nullif(btrim(p_datos->>'nota'), ''))
  returning id into v_id;
  return v_id;
end;
$$;

-- p_accion:
--   debitar   (propio entregado; p_datos.fecha)
--   depositar (terceros en cartera; p_datos.cuenta_id y fecha)
--   rechazar  (propio entregado o terceros en cartera, endosado o depositado; p_datos.fecha y p_motivo)
--   anular    (terceros en cartera, sin cobro; p_motivo)
-- Devuelve {estado, revertido}: revertido es lo que volvió a deberse en los gastos.
create or replace function public.cheques_marcar(p_id uuid, p_accion text, p_datos jsonb default '{}'::jsonb, p_motivo text default null)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
  v_ch      cheques%rowtype;
  v_p       pagos%rowtype;
  v_pago_id uuid;
  v_accion  text := lower(btrim(coalesce(p_accion, '')));
  v_hoy     date := _hoy_ar();
  v_fecha   date;
  v_cta     cajas%rowtype;
  v_propio  boolean;
  v_motivo  text := nullif(btrim(p_motivo), '');
  v_revierte boolean := false;
  v_sobra   numeric;
  v_resto   numeric;
  v_m       numeric;
  v_rev     numeric := 0;
  v_antes   numeric;
  v_desp    numeric;
  r         record;
begin
  if not _tesoreria_gestionar() then
    raise exception 'No tenés permiso para gestionar cheques.';
  end if;
  -- Mismo orden de bloqueo que pagos_anular: gastos, pago, cheque.
  select pago_id into v_pago_id from cheques where id = p_id;
  if v_pago_id is not null then
    perform 1 from gastos where id in (select gasto_id from gastos_pagos where pago_id = v_pago_id) order by id for update;
    select * into v_p from pagos where id = v_pago_id for update;
  end if;
  select * into v_ch from cheques where id = p_id for update;
  if not found then
    raise exception 'No encontramos ese cheque. Recargá la página.';
  end if;
  if v_ch.pago_id is distinct from v_pago_id then
    raise exception 'El cheque cambió mientras lo mirabas. Recargá la página.';
  end if;
  v_propio := v_ch.tipo in ('propio', 'echeq_propio');
  v_fecha := coalesce(nullif(p_datos->>'fecha', '')::date, v_hoy);
  if v_fecha > v_hoy then
    raise exception 'La fecha no puede ser posterior a hoy.';
  end if;

  if v_accion = 'debitar' then
    if not v_propio then
      raise exception 'Solo un cheque propio se debita. Uno de terceros se deposita.';
    end if;
    if v_ch.estado <> 'entregado' then
      raise exception 'El cheque N° % está %: no se puede debitar.', v_ch.numero, _cheque_estado_texto(v_ch.estado);
    end if;
    if v_fecha < v_p.fecha then
      raise exception 'El débito no puede ser anterior al pago (%).', to_char(v_p.fecha, 'DD/MM/YYYY');
    end if;
    update cheques set estado = 'debitado', debito_fecha = v_fecha, updated_at = now() where id = p_id;

  elsif v_accion = 'depositar' then
    if v_propio then
      raise exception 'Un cheque propio no se deposita: se debita de su cuenta.';
    end if;
    if v_ch.estado <> 'en_cartera' then
      raise exception 'El cheque N° % ya no está en la cartera (está %). Recargá la página.', v_ch.numero, _cheque_estado_texto(v_ch.estado);
    end if;
    select * into v_cta from cajas where id = nullif(p_datos->>'cuenta_id', '')::uuid;
    if not found then
      raise exception 'Elegí en qué cuenta se deposita.';
    end if;
    if v_cta.tipo <> 'banco' then
      raise exception 'Un cheque se deposita en una cuenta de banco: % es de tipo %.', v_cta.nombre, v_cta.tipo;
    end if;
    if not coalesce(v_cta.activo, true) then
      raise exception 'La cuenta % está dada de baja.', v_cta.nombre;
    end if;
    update cheques set estado = 'depositado', deposito_cuenta_id = v_cta.id, deposito_fecha = v_fecha, updated_at = now() where id = p_id;

  elsif v_accion = 'rechazar' then
    if v_motivo is null then
      raise exception 'Contá por qué se rechazó el cheque.';
    end if;
    if v_propio and v_ch.estado <> 'entregado' then
      raise exception 'Solo se rechaza un cheque entregado: el N° % está %.', v_ch.numero, _cheque_estado_texto(v_ch.estado);
    end if;
    if not v_propio and v_ch.estado not in ('en_cartera', 'endosado', 'depositado') then
      raise exception 'El cheque N° % está %: no se puede rechazar.', v_ch.numero, _cheque_estado_texto(v_ch.estado);
    end if;
    if v_ch.estado = 'depositado' and v_fecha < v_ch.deposito_fecha then
      raise exception 'El rechazo no puede ser anterior al depósito (%).', to_char(v_ch.deposito_fecha, 'DD/MM/YYYY');
    end if;
    v_revierte := v_ch.estado in ('entregado', 'endosado') and v_p.id is not null and v_p.anulado_en is null;
    if v_revierte then
      if v_fecha < v_p.fecha then
        raise exception 'El rechazo no puede ser anterior al pago (%).', to_char(v_p.fecha, 'DD/MM/YYYY');
      end if;
      v_sobra := greatest(_pago_sobrante(v_p.id), 0);
      if v_p.proveedor_id is not null then
        v_antes := proveedores_saldo_favor(v_p.proveedor_id);
      end if;
    end if;
    perform _motivo(v_motivo);
    update cheques set estado = 'rechazado', rechazo_fecha = v_fecha, rechazo_motivo = v_motivo, updated_at = now() where id = p_id;
    perform _motivo(null);

    if v_revierte then
      -- Primero se come el sobrante del pago; el resto vuelve a deberse, de lo que vence después a lo que vence antes.
      v_resto := v_ch.importe - v_sobra;
      for r in
        select a.gasto_id, sum(a.monto) as neto
        from gastos_pagos a
        join gastos g on g.id = a.gasto_id
        where a.pago_id = v_p.id and g.comprobante_tipo is distinct from 'NC'
        group by a.gasto_id, g.fecha_vencimiento, g.fecha
        having sum(a.monto) > 0
        order by coalesce((select min(coalesce(v.fecha, g.fecha_vencimiento, g.fecha)) from gastos_vencimientos v where v.gasto_id = a.gasto_id),
                          g.fecha_vencimiento, g.fecha) desc,
                 g.fecha desc, a.gasto_id desc
      loop
        exit when v_resto <= 0.004;
        v_m := least(r.neto, v_resto);
        insert into gastos_pagos (pago_id, gasto_id, monto, cheque_id) values (v_p.id, r.gasto_id, -v_m, p_id);
        v_rev := v_rev + v_m;
        v_resto := v_resto - v_m;
      end loop;
      for r in select distinct gasto_id from gastos_pagos where pago_id = v_p.id loop
        perform gastos_recalcular_estado(r.gasto_id);
      end loop;
      if v_p.proveedor_id is not null then
        v_desp := proveedores_saldo_favor(v_p.proveedor_id);
        if v_desp < -0.004 and v_desp < v_antes - 0.004 then
          raise exception 'Lo que sobró de ese pago ya se usó como saldo a favor en otro pago: anulá primero ese pago y después rechazá el cheque.';
        end if;
      end if;
    end if;

  elsif v_accion = 'anular' then
    if v_propio then
      raise exception 'Un cheque propio se anula anulando el pago.';
    end if;
    if v_motivo is null then
      raise exception 'Contá por qué se anula el cheque.';
    end if;
    if v_ch.estado <> 'en_cartera' then
      raise exception 'El cheque N° % está %: solo se anula uno que sigue en la cartera.', v_ch.numero, _cheque_estado_texto(v_ch.estado);
    end if;
    if v_ch.cobro_id is not null then
      raise exception 'Ese cheque entró con un cobro: se anula anulando el cobro.';
    end if;
    perform _motivo(v_motivo);
    update cheques set estado = 'anulado', anulado_motivo = v_motivo, updated_at = now() where id = p_id;
    perform _motivo(null);

  else
    raise exception 'No sabemos qué hacer con «%».', p_accion;
  end if;

  return jsonb_build_object('estado', (select estado from cheques where id = p_id), 'revertido', v_rev);
end;
$$;

-- ---------------------------------------------------------------------------- 5. vistas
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
       coalesce((select sum(-a.monto) from gastos_pagos a where a.cheque_id = ch.id), 0) as revertido
from cheques ch
left join cajas c on c.id = ch.cuenta_id
left join cajas d on d.id = ch.deposito_cuenta_id
left join pagos p on p.id = ch.pago_id
left join proveedores pr on pr.id = p.proveedor_id
left join profiles rp on rp.id = ch.registrado_por;

-- Columnas nuevas al final: la reversión de un cheque rechazado.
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
       (select count(distinct x.gasto_id) from gastos_pagos x where x.pago_id = p.id) as pago_gastos,
       p.cuenta_id,
       p.nota,
       a.id as aplicacion_id,
       a.cheque_id,
       ch.numero as cheque_numero,
       ch.rechazo_fecha as cheque_rechazo_fecha,
       ch.rechazo_motivo as cheque_rechazo_motivo,
       (select string_agg(_cheque_tipo_texto(x.tipo) || ' N° ' || x.numero, ', ' order by x.numero)
        from cheques x where x.pago_id = p.id) as pago_cheques
from gastos_pagos a
join pagos p on p.id = a.pago_id
left join cajas c on c.id = p.cuenta_id
left join profiles rp on rp.id = p.registrado_por
left join profiles ap on ap.id = p.anulado_por
left join cheques ch on ch.id = a.cheque_id
where es_admin() or tiene_permiso('gastos.pagar');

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
  select a.cuenta_id, a.fecha, 2, 'ajuste', 'ajustes_saldo', a.id, 'Ajuste · ' || a.motivo, a.diferencia, a.created_at
  from ajustes_saldo a
  where a.anulado_en is null
)
select d.*
from docs d
join cajas c on c.id = d.cuenta_id
where c.saldo_inicial is not null and d.fecha >= c.saldo_inicial_fecha;

-- ---------------------------------------------------------------------------- 6. permisos
revoke all on table public.cheques from anon;
revoke insert, update, delete, truncate on table public.cheques from authenticated;
revoke all on table public.v_cheques from anon;
revoke all on function public._pago_rechazado(uuid) from public, anon, authenticated;
revoke all on function public._pago_sobrante(uuid) from public, anon, authenticated;
revoke all on function public._pagos_cheque_por_registrar() from public, anon, authenticated;
revoke all on function public.cheques_cartera_cargar(jsonb) from public, anon;
revoke all on function public.cheques_marcar(uuid, text, jsonb, text) from public, anon;
revoke all on function public.pagos_registrar(jsonb, jsonb) from public, anon;
revoke all on function public.pagos_anular(uuid, text) from public, anon;
revoke all on function public.proveedores_saldo_favor(uuid) from public, anon;
grant execute on function public.cheques_cartera_cargar(jsonb) to authenticated;
grant execute on function public.cheques_marcar(uuid, text, jsonb, text) to authenticated;
