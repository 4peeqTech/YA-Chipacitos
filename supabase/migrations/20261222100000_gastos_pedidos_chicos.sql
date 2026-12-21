-- Pedidos chicos de Gastos (22-12, reunión con Nico del 21-12).
--
-- 1. Proveedores de nómina: para pagar sueldos sin módulo de empleados, el empleado se da de alta
--    como proveedor de tipo «nómina», sin CUIT. No aparece en Compras.
-- 2. El motivo de «sin factura» deja de ser obligatorio («dejar el campo, sacarle que sea obligatorio»).
-- Down: docs/gastos/down/20261222100000_gastos_pedidos_chicos.sql

-- 1. Tipo de proveedor
alter table public.proveedores add column if not exists tipo text not null default 'proveedor';
alter table public.proveedores drop constraint if exists proveedores_tipo_check;
alter table public.proveedores add constraint proveedores_tipo_check check (tipo in ('proveedor', 'nomina'));
comment on column public.proveedores.tipo is
  '22-12: «nomina» = un empleado al que se le pagan sueldos (sin CUIT obligatorio, fuera de Compras).';

drop function if exists public.proveedores_alta_rapida(text, text, text);
create or replace function public.proveedores_alta_rapida(
  p_nombre text default null,
  p_cuit   text default null,
  p_cuenta text default null,
  p_tipo   text default 'proveedor'
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_nombre text := btrim(coalesce(p_nombre, ''));
  v_cuit   text := public._cuit_normalizar(p_cuit);
  v_tipo   text := coalesce(nullif(btrim(p_tipo), ''), 'proveedor');
  v_id     uuid;
  v_otro   record;
begin
  if not (es_admin() or tiene_permiso('pantalla:gastos') or tiene_permiso('pantalla:proveedores')) then
    raise exception 'No tenés permiso para dar de alta proveedores.';
  end if;
  if v_tipo not in ('proveedor', 'nomina') then raise exception 'El tipo tiene que ser proveedor o nómina.'; end if;
  if v_nombre = '' then
    raise exception '%', case when v_tipo = 'nomina' then 'Falta el nombre del empleado.' else 'Falta el nombre del proveedor.' end;
  end if;
  -- Un empleado (nómina) puede no tener CUIT; si lo tiene, se valida igual.
  if v_cuit is null and v_tipo = 'proveedor' then raise exception 'Falta el CUIT del proveedor.'; end if;
  if v_cuit is not null and not public._cuit_valido(v_cuit) then raise exception 'El CUIT % no es válido.', p_cuit; end if;
  if v_cuit is not null and exists (select 1 from proveedores where estado = 'activo' and public._cuit_normalizar(cuit) = v_cuit) then
    raise exception 'Ya hay un proveedor con el CUIT %.', p_cuit;
  end if;
  -- Mismo criterio que proveedores_guardar: un archivado con ese nombre se reactiva.
  select nombre, estado into v_otro from proveedores where lower(btrim(nombre)) = lower(v_nombre) limit 1;
  if found then
    if v_otro.estado = 'archivado' then
      raise exception 'Ya existe un proveedor llamado "%" (archivado): reactivalo en lugar de crear otro.', v_otro.nombre;
    end if;
    raise exception 'Ya existe un proveedor llamado "%".', v_otro.nombre;
  end if;
  if nullif(btrim(coalesce(p_cuenta, '')), '') is not null and not public._gastos_cuenta_valida(btrim(p_cuenta)) then
    raise exception 'La cuenta % no existe o no se puede usar para gastos.', p_cuenta;
  end if;

  insert into proveedores (nombre, cuit, cuenta, a_revisar, estado, tipo)
  values (v_nombre,
          case when v_cuit is null then null else substr(v_cuit, 1, 2) || '-' || substr(v_cuit, 3, 8) || '-' || substr(v_cuit, 11, 1) end,
          nullif(btrim(coalesce(p_cuenta, '')), ''), v_tipo = 'proveedor', 'activo', v_tipo)
  returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.proveedores_alta_rapida(text, text, text, text) from public, anon;
grant execute on function public.proveedores_alta_rapida(text, text, text, text) to authenticated;

-- 2. gastos_guardar sin el motivo obligatorio de «sin factura» (base: 20261220120000_solo_credito_fiscal)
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
