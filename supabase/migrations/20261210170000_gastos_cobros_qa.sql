-- ============================================================================
-- Gastos G7, correcciones del QA (2026-12-10). Épica Gastos y pagos.
--
-- - Un cheque de terceros no se carga dos veces: índice único por banco y
--   número (sin los anulados). cobros_registrar ya lo chequeaba, pero dos
--   cobros al mismo tiempo podían pasar los dos; ahora el segundo da el mismo
--   mensaje claro.
-- - fudo_cobros_aplicar toma un lock por local: «Actualizar» y el cron sobre el
--   mismo local van en fila en vez de chocar por clave duplicada.
-- Down: docs/gastos/down/20261210170000_gastos_cobros_qa.sql
-- ============================================================================

create unique index if not exists cheques_terceros_numero_key
  on public.cheques (lower(btrim(coalesce(banco, ''))), btrim(numero))
  where tipo in ('terceros', 'echeq_terceros') and estado <> 'anulado';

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
$$;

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
