-- Down de 20261210120000_gastos_pagos_documento (G5): vuelve a un pago por gasto.
-- Cada aplicación vuelve a ser un pago con los datos de su documento (un pago de varios
-- gastos queda partido en uno por gasto). Las NC aplicadas en negativo no tienen lugar en el
-- modelo viejo: se borran (el gasto NC vuelve a «A favor»). Los pagos con sobrante se pierden.
begin;
select set_config('app.sin_historial', 'on', true);

alter table public.gastos_pagos
  add column if not exists fecha date,
  add column if not exists forma_pago text,
  add column if not exists caja text,
  add column if not exists comprobante_url text,
  add column if not exists origen text not null default 'app',
  add column if not exists fudo_payment_id text,
  add column if not exists registrado_por uuid,
  add column if not exists anulado_en timestamptz,
  add column if not exists anulado_por uuid,
  add column if not exists anulado_motivo text;

update public.gastos_pagos a
set fecha = p.fecha, forma_pago = coalesce(p.forma_pago, 'Transferencia'), caja = c.nombre, comprobante_url = p.comprobante_url,
    origen = p.origen, fudo_payment_id = p.fudo_payment_id, registrado_por = p.registrado_por,
    anulado_en = p.anulado_en, anulado_por = p.anulado_por, anulado_motivo = p.anulado_motivo
from public.pagos p left join public.cajas c on c.id = p.cuenta_id
where p.id = a.pago_id;

delete from public.gastos_pagos where monto < 0;
alter table public.gastos_pagos alter column fecha set not null, alter column forma_pago set not null;
alter table public.gastos_pagos drop constraint if exists gastos_pagos_monto_check;
alter table public.gastos_pagos add constraint gastos_pagos_monto_check check (monto > 0);
create index if not exists idx_gastos_pagos_gasto on public.gastos_pagos (gasto_id) where anulado_en is null;
create index if not exists idx_gastos_pagos_fecha on public.gastos_pagos (fecha) where anulado_en is null;

-- Funciones y vistas como estaban (cuerpos de dev antes de G5).
CREATE OR REPLACE FUNCTION public.gastos_recalcular_estado(p_id uuid)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gasto  gastos%rowtype;
  v_pagado numeric;
  v_estado text;
begin
  select * into v_gasto from gastos where id = p_id;
  if not found or v_gasto.estado = 'Anulado' then
    return v_gasto.estado;
  end if;
  select coalesce(sum(monto), 0) into v_pagado
  from gastos_pagos where gasto_id = p_id and anulado_en is null;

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
$function$;

CREATE OR REPLACE FUNCTION public.gastos_registrar_pago(p_id uuid DEFAULT NULL::uuid, p_fecha_pago date DEFAULT NULL::date, p_forma_pago text DEFAULT NULL::text, p_caja text DEFAULT NULL::text, p_comprobante_url text DEFAULT NULL::text, p_monto numeric DEFAULT NULL::numeric)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gasto  gastos%rowtype;
  v_pagado numeric;
  v_saldo  numeric;
  v_monto  numeric;
  v_id     uuid;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede registrar pagos.';
  end if;
  if p_fecha_pago is null then
    raise exception 'Elegí la fecha del pago.';
  end if;
  if nullif(btrim(p_forma_pago), '') is null then
    raise exception 'Elegí la forma de pago.';
  end if;
  if nullif(btrim(p_caja), '') is null then
    raise exception 'Elegí de qué caja salió la plata.';
  end if;

  select * into v_gasto from gastos where id = p_id for update;
  if not found then
    raise exception 'No encontramos el gasto. Puede que alguien lo haya eliminado: recargá la página.';
  end if;
  if v_gasto.estado = 'Anulado' then
    raise exception 'Este gasto está anulado: no se paga.';
  end if;

  select coalesce(sum(monto), 0) into v_pagado from gastos_pagos where gasto_id = v_gasto.id and anulado_en is null;
  v_saldo := v_gasto.monto - v_pagado;
  if v_saldo <= 0 then
    raise exception 'Ese gasto ya está pagado. Recargá la página para verlo al día.';
  end if;

  v_monto := round(coalesce(p_monto, v_saldo), 2);
  if v_monto <= 0 then
    raise exception 'El monto del pago tiene que ser mayor a 0.';
  end if;
  if v_monto > v_saldo then
    raise exception 'El pago es mayor a lo que falta pagar (%).', _compras_pesos_txt(v_saldo);
  end if;

  insert into gastos_pagos (gasto_id, fecha, monto, forma_pago, caja, comprobante_url, registrado_por)
  values (v_gasto.id, p_fecha_pago, v_monto, btrim(p_forma_pago), btrim(p_caja),
          nullif(btrim(p_comprobante_url), ''), auth.uid())
  returning id into v_id;

  perform gastos_recalcular_estado(v_gasto.id);
  return v_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.gastos_anular_pago(p_pago_id uuid DEFAULT NULL::uuid, p_motivo text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_gasto_id uuid;
  v_pago     gastos_pagos%rowtype;
begin
  if not es_admin() then
    raise exception 'Solo un administrador puede anular pagos.';
  end if;
  select gasto_id into v_gasto_id from gastos_pagos where id = p_pago_id;
  if not found then
    raise exception 'No encontramos ese pago. Recargá la página.';
  end if;
  -- Primero el gasto: así dos anulaciones del mismo pago van en fila.
  perform 1 from gastos where id = v_gasto_id for update;
  select * into v_pago from gastos_pagos where id = p_pago_id;
  if v_pago.anulado_en is not null then
    raise exception 'Ese pago ya está anulado. Recargá la página para verlo al día.';
  end if;
  if v_pago.origen = 'fudo' then
    raise exception 'Ese pago viene de Fudo: no se anula desde acá.';
  end if;

  update gastos_pagos
    set anulado_en = now(), anulado_por = auth.uid(), anulado_motivo = nullif(btrim(p_motivo), '')
    where id = v_pago.id;
  perform gastos_recalcular_estado(v_pago.gasto_id);
end;
$function$;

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
      insert into gastos_pagos (gasto_id, fecha, monto, forma_pago, caja, comprobante_url, registrado_por)
      values (v_id, (p_pago->>'fecha_pago')::date, v_monto, btrim(p_forma_pago), btrim(p_pago->>'caja'),
              nullif(btrim(p_pago->>'comprobante_url'), ''), auth.uid());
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

  select coalesce(sum(monto), 0) into v_pagado from gastos_pagos where gasto_id = v_gasto.id and anulado_en is null;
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

    select count(*) into v_app from gastos_pagos where gasto_id = v_g.id and anulado_en is null and origen = 'app';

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
        if not exists (select 1 from gastos_pagos where gasto_id = v_g.id and fudo_payment_id = v_pago->>'id' and anulado_en is null) then
          insert into gastos_pagos (gasto_id, fecha, monto, forma_pago, caja, origen, fudo_payment_id)
          values (v_g.id, coalesce((v_pago->>'fecha')::date, v_g.fecha), round((v_pago->>'monto')::numeric, 2),
                  coalesce(nullif(v_pago->>'forma', ''), 'Fudo'), v_caja, 'fudo', v_pago->>'id');
          v_pagos := v_pagos + 1;
        else
          -- Corrige la fecha si cambió (A1: antes se guardaba un día antes).
          update gastos_pagos
            set fecha = coalesce((v_pago->>'fecha')::date, v_g.fecha)
            where gasto_id = v_g.id and fudo_payment_id = v_pago->>'id' and anulado_en is null
              and fecha is distinct from coalesce((v_pago->>'fecha')::date, v_g.fecha);
          if found then
            v_pagos := v_pagos + 1;
          end if;
        end if;
      end loop;
      update gastos_pagos
        set anulado_en = now(), anulado_motivo = 'Ya no figura en Fudo.'
        where gasto_id = v_g.id and origen = 'fudo' and anulado_en is null and not (fudo_payment_id = any(v_pagos_ids));
      if v_g.fudo_revisar then
        update gastos set fudo_revisar = false where id = v_g.id;
      end if;
    else
      -- Pagado en la app: si Fudo bajó el monto por debajo de lo pagado, avisar.
      select coalesce(sum(monto), 0) into v_pagado from gastos_pagos where gasto_id = v_g.id and anulado_en is null;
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
      if exists (select 1 from gastos_pagos where gasto_id = v_g.id and anulado_en is null and origen = 'app') then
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
  if exists (select 1 from gastos_pagos where gasto_id = v_gasto.id and anulado_en is null) then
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
     and exists (select 1 from gastos_pagos p where p.gasto_id = new.id and p.anulado_en is null) then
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
$function$;

CREATE OR REPLACE FUNCTION public.cuentas_pagos_sin_cuenta()
 RETURNS TABLE(pago_id uuid, gasto_id uuid, fecha date, monto numeric, forma_pago text, cuenta text, cuenta_id uuid, local text, proveedor text, motivo text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not _tesoreria_ver() then
    raise exception 'No tenés permiso para ver los saldos.';
  end if;
  return query
  select p.id, p.gasto_id, p.fecha, p.monto, p.forma_pago, c.nombre, c.id, g.local,
         coalesce(pr.nombre, nullif(g.fudo_proveedor, ''), 'sin proveedor'),
         case when f.tipo is null then 'La forma «' || coalesce(p.forma_pago, '—') || '» no está en Formas de pago'
              else 'Pago con ' || p.forma_pago || ' en una cuenta de tipo ' || c.tipo end
  from gastos_pagos p
  join cajas c on c.nombre = p.caja
  join gastos g on g.id = p.gasto_id
  left join proveedores pr on pr.id = g.proveedor_id
  left join formas_pago f on f.nombre = p.forma_pago
  where p.anulado_en is null
    and g.anulado_en is null
    and c.saldo_inicial is not null
    and p.fecha >= c.saldo_inicial_fecha
    and coalesce(f.tipo, '') not in ('cheque_propio', 'echeq_propio', 'cheque_terceros', 'cta_cte', 'saldo_a_favor')
    and not _forma_mueve_cuenta(f.tipo, c.tipo)
  order by p.fecha desc, p.created_at desc;
end;
$function$;

create or replace function public._gastos_pago_no_a_nc()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.anulado_en is null and exists (select 1 from gastos where id = new.gasto_id and comprobante_tipo = 'NC') then
    raise exception 'Una nota de crédito no se paga: es plata a favor con el proveedor y se descuenta al pagarle una factura.';
  end if;
  return new;
end;
$$;

drop view if exists public.v_gastos_pagos;
create or replace view public.v_gastos_pagos as
 SELECT p.id,
    p.gasto_id,
    p.fecha,
    p.monto,
    p.forma_pago,
    p.caja,
    p.comprobante_url,
    p.origen,
    p.fudo_payment_id,
    p.registrado_por,
    p.created_at,
    p.anulado_en,
    p.anulado_por,
    p.anulado_motivo,
    rp.nombre AS registrado_por_nombre,
    ap.nombre AS anulado_por_nombre
   FROM gastos_pagos p
     LEFT JOIN profiles rp ON rp.id = p.registrado_por
     LEFT JOIN profiles ap ON ap.id = p.anulado_por
  WHERE es_admin();

create or replace view public.v_gastos as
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
    COALESCE(pg.pagado, 0::numeric) AS pagado,
    GREATEST(g.monto - COALESCE(pg.pagado, 0::numeric), 0::numeric) AS saldo,
    COALESCE(pg.pagos, 0::bigint) AS pagos,
    COALESCE(adj.adjuntos, 0::bigint) AS adjuntos,
    (g.estado = ANY (ARRAY['Pendiente de pago'::text, 'Parcial'::text])) AND g.fecha_vencimiento < CURRENT_DATE AND g.comprobante_tipo IS DISTINCT FROM 'NC'::text AS vencido,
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
            WHEN g.comprobante_tipo = 'NC'::text THEN '-1'::integer
            ELSE 1
        END AS signo,
    COALESCE(co.costo, 0::numeric) AS costo,
    COALESCE(rep.reparto, '[]'::jsonb) AS reparto,
    COALESCE(ven.vencimientos, '[]'::jsonb) AS vencimientos
   FROM gastos g
     LEFT JOIN plan_cuentas cu ON cu.codigo = g.cuenta
     LEFT JOIN proveedores pr ON pr.id = g.proveedor_id
     LEFT JOIN profiles pc ON pc.id = g.created_by
     LEFT JOIN profiles pa ON pa.id = g.anulado_por
     LEFT JOIN compras_facturas f ON f.gasto_id = g.id
     LEFT JOIN compras_pedidos ped ON ped.id = f.pedido_id
     LEFT JOIN LATERAL ( SELECT sum(p.monto) AS pagado,
            count(*) AS pagos
           FROM gastos_pagos p
          WHERE p.gasto_id = g.id AND p.anulado_en IS NULL) pg ON true
     LEFT JOIN LATERAL ( SELECT p.fecha,
            p.caja,
            p.comprobante_url,
            p.forma_pago,
            p.registrado_por
           FROM gastos_pagos p
          WHERE p.gasto_id = g.id AND p.anulado_en IS NULL
          ORDER BY p.fecha DESC, p.created_at DESC
         LIMIT 1) up ON true
     LEFT JOIN profiles pp ON pp.id = up.registrado_por
     LEFT JOIN LATERAL ( SELECT count(*) AS adjuntos
           FROM gastos_adjuntos a
          WHERE a.gasto_id = g.id) adj ON true
     LEFT JOIN LATERAL ( SELECT sum(c.costo) AS costo
           FROM v_gastos_costo_unidad c
          WHERE c.gasto_id = g.id) co ON true
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('unidad', r.unidad, 'porcentaje', r.porcentaje, 'importe', r.importe) ORDER BY r.unidad) AS reparto
           FROM gastos_reparto r
          WHERE r.gasto_id = g.id) rep ON true
     LEFT JOIN LATERAL ( SELECT jsonb_agg(jsonb_build_object('nro', v.nro, 'fecha', v.fecha, 'importe', v.importe) ORDER BY v.nro) AS vencimientos
           FROM gastos_vencimientos v
          WHERE v.gasto_id = g.id) ven ON true
  WHERE es_admin();

create or replace view public.v_cuentas_movimientos with (security_invoker = true) as
 WITH docs AS (
         SELECT c_1.id AS cuenta_id,
            c_1.saldo_inicial_fecha AS fecha,
            0 AS orden_dia,
            'saldo_inicial'::text AS tipo,
            'cajas'::text AS documento,
            c_1.id AS documento_id,
            'Saldo inicial'::text AS descripcion,
            c_1.saldo_inicial AS importe,
            c_1.created_at AS creado
           FROM cajas c_1
          WHERE c_1.saldo_inicial IS NOT NULL
        UNION ALL
         SELECT m.cuenta_origen,
            m.fecha,
            1,
            'movimiento'::text,
            'movimientos_cuentas'::text,
            m.id,
            _movimiento_descripcion(m.tipo, true, d_1.nombre, m.motivo) AS _movimiento_descripcion,
            - m.importe,
            m.created_at
           FROM movimientos_cuentas m
             JOIN cajas d_1 ON d_1.id = m.cuenta_destino
          WHERE m.anulado_en IS NULL
        UNION ALL
         SELECT m.cuenta_destino,
            m.fecha,
            1,
            'movimiento'::text,
            'movimientos_cuentas'::text,
            m.id,
            _movimiento_descripcion(m.tipo, false, o.nombre, m.motivo) AS _movimiento_descripcion,
            m.importe,
            m.created_at
           FROM movimientos_cuentas m
             JOIN cajas o ON o.id = m.cuenta_origen
          WHERE m.anulado_en IS NULL
        UNION ALL
         SELECT c_1.id,
            p.fecha,
            1,
            'pago'::text,
            'gastos_pagos'::text,
            p.id,
            (('Pago a '::text || COALESCE(pr.nombre, NULLIF(g.fudo_proveedor, ''::text), 'sin proveedor'::text)) || COALESCE(' · '::text || NULLIF(g.comprobante_numero, ''::text), ''::text)) || COALESCE(' · '::text || p.forma_pago, ''::text),
            - p.monto,
            p.created_at
           FROM gastos_pagos p
             JOIN cajas c_1 ON c_1.nombre = p.caja
             JOIN gastos g ON g.id = p.gasto_id
             LEFT JOIN proveedores pr ON pr.id = g.proveedor_id
             LEFT JOIN formas_pago f ON f.nombre = p.forma_pago
          WHERE p.anulado_en IS NULL AND _forma_mueve_cuenta(f.tipo, c_1.tipo)
        UNION ALL
         SELECT a.cuenta_id,
            a.fecha,
            2,
            'ajuste'::text,
            'ajustes_saldo'::text,
            a.id,
            'Ajuste · '::text || a.motivo,
            a.diferencia,
            a.created_at
           FROM ajustes_saldo a
          WHERE a.anulado_en IS NULL
        )
 SELECT d.cuenta_id,
    d.fecha,
    d.orden_dia,
    d.tipo,
    d.documento,
    d.documento_id,
    d.descripcion,
    d.importe,
    d.creado
   FROM docs d
     JOIN cajas c ON c.id = d.cuenta_id
  WHERE c.saldo_inicial IS NOT NULL AND d.fecha >= c.saldo_inicial_fecha;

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
      select sum(p.monto)
      from gastos_pagos p
      join v_gastos g on g.id = p.gasto_id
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


drop function if exists public.cuentas_para_pagar();
drop function if exists public.gastos_recurrente_cuenta_debito(uuid, uuid);
drop function if exists public.gastos_agenda();
drop function if exists public.pagos_anular(uuid, text);
drop function if exists public.pagos_registrar(jsonb, jsonb);
drop function if exists public.proveedores_saldo_favor(uuid);
drop function if exists public.gastos_vencimientos_saldo(uuid);
drop function if exists public._pago_crear(date, uuid, text, uuid, numeric, text, text, text, uuid, numeric);
drop function if exists public._puede_pagar();
drop function if exists public._forma_cuenta_texto(text);
drop function if exists public._forma_cuenta_valida(text, text);
drop function if exists public._cuenta_por_nombre(text);
drop function if exists public._gasto_pagado(uuid);

alter table public.gastos_pagos drop column if exists pago_id, drop column if exists cheque_id;
drop table if exists public.pagos;
alter table public.gastos_recurrentes drop column if exists cuenta_debito_id;
delete from public.formas_pago where nombre = 'Saldo a favor' and not exists (select 1 from public.gastos where forma_pago = 'Saldo a favor');

select set_config('app.sin_historial', '', true);
delete from supabase_migrations.schema_migrations where version = '20261210120000';
commit;
