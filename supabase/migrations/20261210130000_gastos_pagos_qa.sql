-- ============================================================================
-- Gastos G5, correcciones del QA (2026-12-10). Épica Gastos y pagos.
--
-- - Un gasto sin comprobante (los de FUDO y los que se repiten) no es una NC:
--   comprobante_tipo = 'NC' daba nulo y pagos_registrar no los dejaba pagar.
-- - El mismo gasto dos veces en un pago: rechazado (y unique pago_id + gasto_id).
-- - «Saldo a favor» sin importe usa solo lo que falta y deja el resto a favor.
-- - Dos pagos del mismo proveedor a la vez no gastan dos veces su saldo a favor.
-- - NC que superan a las facturas: un mensaje claro (no «falta −$ …»).
-- - Agenda: el débito automático sale de la forma del gasto que se repite.
-- - Vencimientos y saldo a favor: solo con permiso de pagos o tesorería.
-- - Una NC usada en un pago no vuelve a ser factura; un gasto con pagos no cambia
--   de proveedor; «Ya está pagado» pide una cuenta que exista y coincida con la forma.
-- Down: docs/gastos/down/20261210130000_gastos_pagos_qa.sql
-- ============================================================================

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
  v_todo_favor boolean := false;
  v_neto     numeric;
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

  -- Forma y cuenta.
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
      raise exception 'El importe supera lo que falta pagar (%).', _compras_pesos_txt(v_neto);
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
  where g.estado in ('Pendiente de pago', 'Parcial') and v.saldo > 0
  order by v.fecha, g.fecha, g.id, v.nro;
end;
$$;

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
  if not (_puede_pagar() or _tesoreria_ver()) then
    raise exception 'No tenés permiso para ver los pagos de los gastos.';
  end if;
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
    select sum(p.importe - coalesce((select sum(a.monto) from gastos_pagos a where a.pago_id = p.id), 0))
    from pagos p
    where p.proveedor_id = p_proveedor and p.anulado_en is null), 0);
end;
$$;

create or replace function public._gastos_no_pasar_a_nc_con_pagos()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.comprobante_tipo is distinct from old.comprobante_tipo
     and (new.comprobante_tipo = 'NC' or old.comprobante_tipo = 'NC')
     and exists (select 1 from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = new.id and p.anulado_en is null) then
    if old.comprobante_tipo = 'NC' then
      raise exception 'Esta nota de crédito ya se usó en un pago: anulá ese pago antes de cambiarla.';
    end if;
    raise exception 'Este gasto tiene pagos: anulalos antes de pasarlo a nota de crédito.';
  end if;
  return new;
end;
$$;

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

alter table public.gastos_pagos drop constraint if exists gastos_pagos_pago_gasto_key;
alter table public.gastos_pagos add constraint gastos_pagos_pago_gasto_key unique (pago_id, gasto_id);

revoke all on function public._cuenta_por_nombre(text) from public, anon, authenticated;
