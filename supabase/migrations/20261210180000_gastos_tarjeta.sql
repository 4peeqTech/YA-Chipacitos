-- ============================================================================
-- Gastos G8 (2026-12-10): tarjeta de crédito en cuotas. Épica Gastos y pagos.
--
-- - cajas.dia_cierre (tarjetas, opcional) y tarjeta_cuotas (pago, nro, mes,
--   importe y el movimiento del resumen que la paga), con historial.
-- - pagos_registrar: con tarjeta, `cuotas` de 1 a 24; desde el mes siguiente a
--   la compra, o desde el mismo si es antes del día de cierre; el redondeo en la
--   última. El gasto queda pagado e imputado entero a su mes; la tarjeta debe la
--   compra (el consumo ya restaba de la tarjeta desde G4).
-- - movimientos_registrar: el tipo pago_tarjeta (de un banco o caja a la
--   tarjeta) paga cuotas de esa tarjeta y el importe tiene que ser su suma.
--   movimientos_anular las libera; pagos_anular no anula un consumo con una
--   cuota pagada y, si no, borra sus cuotas.
-- - tarjeta_resumenes (Agenda: lo que se debe por tarjeta y mes) y
--   tarjeta_cuotas_pendientes (Pagar resumen).
-- - «Ya está pagado» con tarjeta se rechaza (no crearía las cuotas).
-- - cuentas_guardar: el día de cierre; y renombrar una cuenta ya no toca
--   gastos_pagos.caja, que G5 borró (renombrar fallaba desde G5).
-- Solo agrega (o amplía con parámetros opcionales): se puede aplicar antes del merge.
-- Down: docs/gastos/down/20261210180000_gastos_tarjeta.sql
-- ============================================================================

alter table public.cajas add column if not exists dia_cierre smallint;
alter table public.cajas drop constraint if exists cajas_dia_cierre_check;
alter table public.cajas add constraint cajas_dia_cierre_check check (dia_cierre is null or dia_cierre between 1 and 31);

create table if not exists public.tarjeta_cuotas (
  id             uuid primary key default gen_random_uuid(),
  pago_id        uuid not null references public.pagos(id),
  nro            int not null check (nro between 1 and 24),
  mes            date not null check (extract(day from mes) = 1),
  importe        numeric(14, 2) not null check (importe > 0),
  movimiento_id  uuid references public.movimientos_cuentas(id),
  created_at     timestamptz not null default now(),
  unique (pago_id, nro)
);
create index if not exists tarjeta_cuotas_pendientes_idx on public.tarjeta_cuotas (mes) where movimiento_id is null;
create index if not exists tarjeta_cuotas_movimiento_idx on public.tarjeta_cuotas (movimiento_id) where movimiento_id is not null;

alter table public.tarjeta_cuotas enable row level security;
drop policy if exists "tarjeta_cuotas_lectura" on public.tarjeta_cuotas;
create policy "tarjeta_cuotas_lectura" on public.tarjeta_cuotas for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')) or (select _tesoreria_ver()));

drop trigger if exists tarjeta_cuotas_historial on public.tarjeta_cuotas;
create trigger tarjeta_cuotas_historial after insert or update or delete on public.tarjeta_cuotas
  for each row execute function public.historial_registrar();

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
  v_cierre int;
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
  v_cierre := case when v_d ? 'dia_cierre' then nullif(v_d->>'dia_cierre', '')::int else v_c.dia_cierre end;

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
  if v_cierre is not null and v_cierre not between 1 and 31 then
    raise exception 'El día de cierre va de 1 a 31.';
  end if;
  -- G8: el día de cierre es de las tarjetas.
  if v_tipo <> 'tarjeta' then
    v_cierre := null;
  end if;
  if v_d ? 'unidad' and nullif(v_d->>'unidad', '') is not null
     and not exists (select 1 from locales_config where sucursal = v_d->>'unidad') then
    raise exception 'No encontré la unidad %.', v_d->>'unidad';
  end if;

  if p_id is null then
    insert into cajas (nombre, tipo, unidad, razon_social_id, banco, alias_cbu, saldo_inicial, saldo_inicial_fecha, activo, dia_cierre)
    values (v_nombre, v_tipo, nullif(v_d->>'unidad', ''), nullif(v_d->>'razon_social_id', '')::uuid,
            nullif(btrim(v_d->>'banco'), ''), nullif(btrim(v_d->>'alias_cbu'), ''), v_saldo, v_fecha,
            coalesce((v_d->>'activo')::boolean, true), v_cierre)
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
    dia_cierre = v_cierre,
    updated_at = now()
  where id = p_id;
  perform _motivo(null);
  return p_id;
end;
$$;

drop function if exists public.cuentas_para_pagar();
create function public.cuentas_para_pagar()
returns table (id uuid, nombre text, tipo text, unidad text, ultimo_ajuste date, dia_cierre int)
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
         (select max(a.fecha) from ajustes_saldo a where a.cuenta_id = c.id and a.anulado_en is null),
         c.dia_cierre::int
  from cajas c
  where coalesce(c.activo, true)
  order by c.nombre;
end;
$$;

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
  v_cuotas   int;
  v_cuota    numeric;
  v_mes1     date;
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
  -- G8: con tarjeta, las cuotas (por defecto una).
  v_cuotas := nullif(p_pago->>'cuotas', '')::int;
  if v_cuotas is not null and v_forma.tipo <> 'tarjeta' and v_cuotas <> 1 then
    raise exception 'Las cuotas son solo para pagos con tarjeta.';
  end if;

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
    if v_forma.tipo = 'tarjeta' then
      v_cuotas := coalesce(v_cuotas, 1);
      if v_cuotas not between 1 and 24 then
        raise exception 'Las cuotas van de 1 a 24.';
      end if;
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
  elsif v_forma.tipo = 'tarjeta' then
    -- Desde el mes siguiente, o desde el mismo si la compra es antes del cierre de la tarjeta. El redondeo, en la última.
    v_mes1 := date_trunc('month', v_fecha)::date
              + case when v_cuenta.dia_cierre is not null and extract(day from v_fecha) < v_cuenta.dia_cierre then 0 else 1 end * interval '1 month';
    v_cuota := round(v_importe / v_cuotas, 2);
    insert into tarjeta_cuotas (pago_id, nro, mes, importe)
    select v_id, k, (v_mes1 + (k - 1) * interval '1 month')::date,
           case when k = v_cuotas then v_importe - v_cuota * (v_cuotas - 1) else v_cuota end
    from generate_series(1, v_cuotas) k;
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
  -- G8: una cuota ya pagada en un resumen ataja la anulación.
  perform 1 from tarjeta_cuotas where pago_id = p_id order by nro for update;
  if exists (select 1 from tarjeta_cuotas where pago_id = p_id and movimiento_id is not null) then
    raise exception 'Primero anulá el pago del resumen que pagó sus cuotas (Tesorería › Cuentas, en la tarjeta).';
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
  delete from tarjeta_cuotas where pago_id = p_id;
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

create or replace function public._pagos_cheque_por_registrar()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.origen = 'app'
     and coalesce(current_setting('app.pago_cheques', true), '') <> 'on'
     and exists (select 1 from formas_pago where nombre = new.forma_pago and tipo in ('cheque_propio', 'echeq_propio', 'cheque_terceros', 'tarjeta')) then
    raise exception 'Con «%» se paga desde Registrar pago (con los cheques o las cuotas): cargá el gasto pendiente y pagalo desde la Agenda de pagos.', new.forma_pago;
  end if;
  return new;
end;
$$;

drop function if exists public.movimientos_registrar(date, uuid, uuid, numeric, text, text);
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
  -- G8: las cuotas que pagaba el resumen vuelven a quedar pendientes.
  update tarjeta_cuotas set movimiento_id = null where movimiento_id = p_id;
  perform _motivo(null);
end;
$$;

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
        from cheques x where x.pago_id = p.id) as pago_cheques,
       (select jsonb_agg(jsonb_build_object('nro', q.nro, 'mes', q.mes, 'importe', q.importe, 'pagada', q.movimiento_id is not null,
                                            'pagada_el', mv.fecha) order by q.nro)
        from tarjeta_cuotas q left join movimientos_cuentas mv on mv.id = q.movimiento_id
        where q.pago_id = p.id) as pago_cuotas
from gastos_pagos a
join pagos p on p.id = a.pago_id
left join cajas c on c.id = p.cuenta_id
left join profiles rp on rp.id = p.registrado_por
left join profiles ap on ap.id = p.anulado_por
left join cheques ch on ch.id = a.cheque_id
where es_admin() or tiene_permiso('gastos.pagar');


-- Lo que se debe de cada tarjeta, por mes (cuotas sin pagar de compras vivas). Agenda de pagos.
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

-- Las cuotas sin pagar de una tarjeta, con su compra. Pagar resumen.
create or replace function public.tarjeta_cuotas_pendientes(p_cuenta uuid)
returns table (id uuid, pago_id uuid, nro int, de int, mes date, importe numeric, fecha_compra date, proveedor text, detalle text)
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not (_puede_pagar() or _tesoreria_ver()) then
    raise exception 'No tenés permiso para ver las cuotas de las tarjetas.';
  end if;
  return query
  select q.id, q.pago_id, q.nro, (select count(*)::int from tarjeta_cuotas z where z.pago_id = q.pago_id), q.mes, q.importe, p.fecha,
         coalesce(pr.nombre, 'Sin proveedor'),
         (select string_agg(coalesce(cu.nombre, g.observaciones, g.categoria), ' · ')
          from gastos_pagos a join gastos g on g.id = a.gasto_id left join plan_cuentas cu on cu.codigo = g.cuenta
          where a.pago_id = p.id and a.cheque_id is null)
  from tarjeta_cuotas q
  join pagos p on p.id = q.pago_id
  left join proveedores pr on pr.id = p.proveedor_id
  where p.cuenta_id = p_cuenta and q.movimiento_id is null and p.anulado_en is null
  order by q.mes, p.fecha, q.nro;
end;
$$;

-- ---------------------------------------------------------------------------- permisos
revoke all on table public.tarjeta_cuotas from anon;
revoke insert, update, delete, truncate on table public.tarjeta_cuotas from authenticated;
revoke all on function public.tarjeta_resumenes() from public, anon;
revoke all on function public.tarjeta_cuotas_pendientes(uuid) from public, anon;
revoke all on function public.cuentas_para_pagar() from public, anon;
revoke all on function public.movimientos_registrar(date, uuid, uuid, numeric, text, text, uuid[]) from public, anon;
revoke all on function public.movimientos_anular(uuid, text) from public, anon;
revoke all on function public.cuentas_guardar(uuid, jsonb) from public, anon;
revoke all on function public.pagos_registrar(jsonb, jsonb) from public, anon;
revoke all on function public.pagos_anular(uuid, text) from public, anon;
grant execute on function public.tarjeta_resumenes() to authenticated;
grant execute on function public.tarjeta_cuotas_pendientes(uuid) to authenticated;
grant execute on function public.cuentas_para_pagar() to authenticated;
grant execute on function public.movimientos_registrar(date, uuid, uuid, numeric, text, text, uuid[]) to authenticated;
