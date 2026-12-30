-- ============================================================================
-- Una forma de pago apagada (formas_pago.activo = false) ya no se puede elegir (decidido por Santi el 30-12).
--
-- Hasta ahora solo dejaba de ofrecerse en pantalla. Lo rechazan las cuatro funciones donde alguien la elige: cargar o
-- editar un gasto, un gasto que se repite, un pago y un cobro.
-- Sigue andando, a propósito:
-- - editar un gasto o un gasto que se repite que ya la tenía, sin cambiarla;
-- - lo que no elige una persona: generar los gastos que se repiten, Fudo, la liquidación semanal (usa «Liquidación», que
--   está apagada), la apertura y la factura de compras. Insertan directo, no pasan por estas funciones.
--
-- Escenarios: docs/gastos/escenarios-formas-apagadas.sql. Reversión: docs/gastos/down/20261231160000_formas_pago_apagadas.sql
-- ============================================================================

-- Una que no está en la lista no se rechaza acá: cada función ya decide qué hace con ella.
create or replace function public._forma_pago_exigir_activa(p_forma text)
returns void language plpgsql stable security definer set search_path = public as $$
begin
  if exists (select 1 from formas_pago where nombre = btrim(p_forma) and activo is false) then
    raise exception '«%» está apagada. Elegí otra forma de pago.', btrim(p_forma);
  end if;
end $$;
revoke execute on function public._forma_pago_exigir_activa(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.pagos_registrar(p_pago jsonb, p_aplicaciones jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  perform _forma_pago_exigir_activa(v_forma.nombre);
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
  -- 20-12: un comprobante solo para el crédito fiscal no se paga.
  if exists (select 1 from gastos g join plan_cuentas cu on cu.codigo = g.cuenta where g.id = any(v_ids) and cu.uso_gastos = 'solo_iva') then
    raise exception 'Es un comprobante solo para el crédito fiscal: no se paga.';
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
$function$;

CREATE OR REPLACE FUNCTION public.gastos_guardar(p_id uuid DEFAULT NULL::uuid, p_fecha date DEFAULT NULL::date, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_forma_pago text DEFAULT NULL::text, p_observaciones text DEFAULT NULL::text, p_pago jsonb DEFAULT NULL::jsonb, p_fecha_vencimiento date DEFAULT NULL::date, p_comprobante jsonb DEFAULT NULL::jsonb, p_sin_proveedor_motivo text DEFAULT NULL::text, p_periodo text DEFAULT NULL::text, p_reparto jsonb DEFAULT NULL::jsonb, p_vencimientos jsonb DEFAULT NULL::jsonb, p_motivo text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_pago_cta   uuid;
  v_pago_ftipo text;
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
  if not _gastos_cargar() then
    raise exception 'No tenés permiso para cargar gastos.';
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
    -- 22-12 (Nico): el motivo de «sin factura» es opcional.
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
    perform _forma_pago_exigir_activa(p_forma_pago);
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
      -- 20-12: un comprobante solo para el crédito fiscal no se paga.
      if exists (select 1 from plan_cuentas where codigo = v_cuenta and uso_gastos = 'solo_iva') then
        raise exception 'Es un comprobante solo para el crédito fiscal: no se carga como pagado.';
      end if;
      -- G5: el pago es un documento con su aplicación. La cuenta viene por id o por el nombre de la caja,
      -- y tiene que existir y coincidir con la forma (las mismas reglas que pagos_registrar).
      if v_tipo = 'NC' then
        raise exception 'Una nota de crédito no se paga: es plata a favor con el proveedor y se descuenta al pagarle una factura.';
      end if;
      v_pago_cta := coalesce(nullif(p_pago->>'cuenta_id', '')::uuid, _cuenta_por_nombre(p_pago->>'caja'));
      if v_pago_cta is null then
        raise exception 'No encontramos la cuenta «%». Recargá la página y elegila de nuevo.', coalesce(p_pago->>'caja', '');
      end if;
      select tipo into v_pago_ftipo from formas_pago where nombre = btrim(p_forma_pago);
      if v_pago_ftipo in ('cta_cte', 'cheque_terceros', 'saldo_a_favor') then
        raise exception 'Con «%» no se carga como pagado: cargalo pendiente y pagalo desde la Agenda de pagos.', btrim(p_forma_pago);
      end if;
      if not _forma_cuenta_valida(v_pago_ftipo, (select tipo from cajas where id = v_pago_cta)) then
        raise exception 'Con % la plata sale de una cuenta de tipo %: % es de tipo %.', btrim(p_forma_pago),
          _forma_cuenta_texto(v_pago_ftipo), (select nombre from cajas where id = v_pago_cta), (select tipo from cajas where id = v_pago_cta);
      end if;
      perform _pago_crear((p_pago->>'fecha_pago')::date, p_proveedor_id, btrim(p_forma_pago),
              v_pago_cta, v_monto,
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
  -- La forma que ya tenía se acepta aunque ahora esté apagada.
  if btrim(p_forma_pago) is distinct from v_gasto.forma_pago then
    perform _forma_pago_exigir_activa(p_forma_pago);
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
  if v_pagado > 0 and p_proveedor_id is distinct from v_gasto.proveedor_id then
    raise exception 'Este gasto ya tiene pagos: el proveedor no se cambia. Si está mal, anulá los pagos primero.';
  end if;
  if v_monto < v_pagado then
    raise exception 'Ya se pagaron % de este gasto: el monto no puede ser menor. Si un pago está mal, anulalo primero.',
      _compras_pesos_txt(v_pagado);
  end if;
  -- Clasificar por primera vez (20-12): ponerle cuenta a uno que no tenía (de Fudo o cargado por el
  -- local) no pide motivo aunque tenga pagos: no cambia la plata ni el mes. Misma regla que
  -- lib/gastos/clasificar.ts. Cualquier otro cambio de un gasto con pagos sigue pidiendo motivo.
  if v_pagado > 0 and not (
       v_gasto.cuenta is null and v_cuenta is not null
       and v_monto = v_gasto.monto and p_fecha = v_gasto.fecha and btrim(p_local) = v_gasto.local
       and btrim(p_forma_pago) = v_gasto.forma_pago
       and coalesce(v_periodo, v_gasto.periodo, to_char(p_fecha, 'YYYY-MM')) = coalesce(v_gasto.periodo, to_char(v_gasto.fecha, 'YYYY-MM'))
     ) then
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

CREATE OR REPLACE FUNCTION public.gastos_recurrente_guardar(p_id uuid DEFAULT NULL::uuid, p_nombre text DEFAULT NULL::text, p_local text DEFAULT NULL::text, p_cuenta text DEFAULT NULL::text, p_proveedor_id uuid DEFAULT NULL::uuid, p_monto numeric DEFAULT NULL::numeric, p_monto_variable boolean DEFAULT false, p_forma_pago text DEFAULT NULL::text, p_vence_dia integer DEFAULT NULL::integer, p_vence_mes_siguiente boolean DEFAULT false, p_desde date DEFAULT NULL::date, p_hasta date DEFAULT NULL::date, p_observaciones text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id     uuid;
  v_cuenta text := nullif(btrim(p_cuenta), '');
  v_sig    boolean := coalesce(p_vence_mes_siguiente, false);
  -- Lo mismo escrito de la forma anterior, solo para la vuelta atrás: «el último día + N» es «el N del mes siguiente».
  v_dia_viejo  int := case when v_sig then 31 else p_vence_dia end;
  v_dias_viejo int := case when v_sig then p_vence_dia else 0 end;
begin
  if not _gastos_config() then
    raise exception 'No tenés permiso para cargar gastos que se repiten.';
  end if;
  if nullif(btrim(p_nombre), '') is null then
    raise exception 'Poné un nombre, por ejemplo "Alquiler San Lorenzo".';
  end if;
  if not exists (select 1 from locales_config where sucursal = btrim(p_local) and activo is not false) then
    raise exception 'Elegí el local.';
  end if;
  if v_cuenta is null then
    raise exception 'Elegí la cuenta del gasto.';
  end if;
  -- G3: el proveedor es obligatorio (se puede dar de alta rápido desde el formulario).
  if p_proveedor_id is null then
    raise exception 'Elegí el proveedor del gasto que se repite (si no está, dalo de alta).';
  end if;
  -- Al editar, la cuenta que ya tenía se acepta aunque haya dejado de usarse en Gastos.
  if not _gastos_cuenta_valida(v_cuenta)
     and not exists (select 1 from gastos_recurrentes where id = p_id and cuenta = v_cuenta) then
    raise exception 'La cuenta % no se usa en Gastos. Elegí otra.', v_cuenta;
  end if;
  if p_monto is null or p_monto <= 0 then
    raise exception 'El monto tiene que ser mayor a 0.';
  end if;
  if nullif(btrim(p_forma_pago), '') is null then
    raise exception 'Elegí la forma de pago.';
  end if;
  -- Al editar, la forma que ya tenía se acepta aunque ahora esté apagada.
  if not exists (select 1 from gastos_recurrentes where id = p_id and forma_pago = btrim(p_forma_pago)) then
    perform _forma_pago_exigir_activa(p_forma_pago);
  end if;
  if p_vence_dia is null or p_vence_dia not between 1 and 31 then
    raise exception 'El día en que vence va del 1 al 31.';
  end if;
  if p_desde is null then
    raise exception 'Elegí desde cuándo se repite.';
  end if;
  if p_hasta is not null and p_hasta < p_desde then
    raise exception 'La fecha de fin no puede ser antes del inicio.';
  end if;

  if p_id is null then
    insert into gastos_recurrentes (nombre, local, cuenta, proveedor_id, monto, monto_variable, forma_pago,
                                    dia_del_mes, dias_para_vencer, vence_dia, vence_mes_siguiente, desde, hasta, observaciones, creado_por)
    values (btrim(p_nombre), btrim(p_local), v_cuenta, p_proveedor_id, round(p_monto, 2),
            coalesce(p_monto_variable, false), btrim(p_forma_pago), v_dia_viejo, v_dias_viejo, p_vence_dia, v_sig, p_desde, p_hasta,
            nullif(btrim(p_observaciones), ''), auth.uid())
    returning id into v_id;
    return v_id;
  end if;

  -- Editar no toca los gastos ya generados: cambia los que vienen.
  update gastos_recurrentes
    set nombre = btrim(p_nombre), local = btrim(p_local), cuenta = v_cuenta,
        proveedor_id = p_proveedor_id, monto = round(p_monto, 2), monto_variable = coalesce(p_monto_variable, false),
        forma_pago = btrim(p_forma_pago), dia_del_mes = v_dia_viejo, dias_para_vencer = v_dias_viejo,
        vence_dia = p_vence_dia, vence_mes_siguiente = v_sig,
        desde = p_desde, hasta = p_hasta, observaciones = nullif(btrim(p_observaciones), ''), updated_at = now()
    where id = p_id
    returning id into v_id;
  if v_id is null then
    raise exception 'No encontramos ese gasto que se repite. Recargá la página.';
  end if;
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.cobros_registrar(p_cobro jsonb, p_cheques jsonb DEFAULT '[]'::jsonb)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
  perform _forma_pago_exigir_activa(v_forma.nombre);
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
    begin
    insert into cheques (tipo, numero, banco, librador, cuit_librador, importe, fecha_emision, fecha_cobro, estado, cobro_id)
    select case when v_forma.tipo = 'echeq_terceros' then 'echeq_terceros' else 'terceros' end,
           btrim(x->>'numero'), btrim(x->>'banco'),
           coalesce(nullif(btrim(x->>'librador'), ''), v_cliente.nombre),
           coalesce(nullif(btrim(x->>'cuit_librador'), ''), case when nullif(btrim(x->>'librador'), '') is null then v_cliente.cuit end),
           round((x->>'importe')::numeric, 2), nullif(x->>'fecha_emision', '')::date, (x->>'fecha_cobro')::date, 'en_cartera', v_id
    from jsonb_array_elements(v_cheques) x;
    exception when unique_violation then
      -- Otro cobro cargó el mismo cheque al mismo tiempo (cheques_terceros_numero_key).
      raise exception 'Uno de los cheques ya está cargado en otro cobro. Recargá Tesorería › Cheques para verlo.';
    end;
  end if;
  return v_id;
end;
$function$;
