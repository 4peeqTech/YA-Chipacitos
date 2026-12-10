-- Down de 20261210160000_gastos_cobros (G7): borra cobros y cobros de Fudo, vuelve las vistas
-- de G6 y la carga provisoria a la cartera. OJO: los cheques que entraron con un cobro quedan
-- en la cartera sin cobro (cobro_id en null).
begin;
drop view if exists public.v_cuentas_movimientos;
create view public.v_cuentas_movimientos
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

drop view if exists public.v_cheques;
create view public.v_cheques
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

update public.cheques set cobro_id = null where cobro_id is not null;
alter table public.cheques drop constraint if exists cheques_cobro_fk;
drop index if exists public.cheques_cobro_idx;
drop function if exists public.cobros_registrar(jsonb, jsonb);
drop function if exists public.cobros_anular(uuid, text);
drop function if exists public.fudo_cobros_aplicar(text, date, date, jsonb, text);
drop function if exists public.fudo_cobros_registrar_error(text, date, date, text, text);
drop function if exists public.cuentas_medios_fudo_guardar(uuid, uuid, boolean);
drop function if exists public.cuentas_fudo_sin_mapear();
drop function if exists public._cobro_cuenta_valida(text, text);
drop table if exists public.fudo_cobros_sync;
drop table if exists public.cuentas_medios_fudo;
drop table if exists public.fudo_cobros_dia;
drop table if exists public.cobros;

drop policy if exists "clientes_lectura" on public.clientes;
create policy "clientes_lectura" on public.clientes for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('tesoreria.ver')));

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

revoke all on function public.cheques_cartera_cargar(jsonb) from public, anon;
grant execute on function public.cheques_cartera_cargar(jsonb) to authenticated;

delete from public.formas_pago f where f.nombre = 'E-Cheq de terceros'
  and not exists (select 1 from public.pagos p where p.forma_pago = f.nombre)
  and not exists (select 1 from public.gastos g where g.forma_pago = f.nombre);
alter table public.formas_pago drop constraint if exists formas_pago_tipo_check;
alter table public.formas_pago
  add constraint formas_pago_tipo_check check (tipo in (
    'efectivo', 'transferencia', 'debito_automatico', 'cheque_propio', 'echeq_propio',
    'cheque_terceros', 'tarjeta', 'saldo_a_favor', 'cta_cte'));

delete from supabase_migrations.schema_migrations where version = '20261210160000';
commit;
