-- Escenarios del QA de G8: pagar la deuda que la tarjeta ya tenía al cargarla (sin cuotas).
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g8-qa.sql
--
-- Antes de aplicar la migración: "begin;" + 20261210190000_gastos_tarjeta_qa.sql + este archivo sin su "begin;".
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role, anon;
grant usage on sequence _r_n_seq to authenticated, service_role, anon;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  v_banco uuid; v_tarj uuid; v_sin uuid; v_prov uuid; g uuid; p uuid; c1 uuid; m1 uuid; m2 uuid; e text; x record;
begin
  v_banco := cuentas_guardar(null, '{"nombre": "QA Esc G8Q Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 1000000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  -- Deuda inicial de $50.000 (una tarjeta guarda lo que debe en negativo).
  v_tarj  := cuentas_guardar(null, '{"nombre": "QA Esc G8Q Visa", "tipo": "tarjeta", "unidad": "YA! FABRICA", "saldo_inicial": -50000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_sin   := cuentas_guardar(null, '{"nombre": "QA Esc G8Q Master", "tipo": "tarjeta", "unidad": "YA! FABRICA", "saldo_inicial": 0, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_prov  := proveedores_alta_rapida('QA G8Q Prov', '20-99999993-0', '5.1.01.01');

  insert into _r (caso, ok, detalle) values ('01 una tarjeta con deuda inicial de $50.000 tiene $50.000 de deuda anterior sin cuotas',
    tarjeta_deuda_anterior(v_tarj) = 50000 and tarjeta_deuda_anterior(v_sin) = 0, tarjeta_deuda_anterior(v_tarj)::text);
  select * into x from tarjeta_resumenes() where cuenta_id = v_tarj;
  insert into _r (caso, ok, detalle) values ('02 la agenda la muestra como «deuda anterior» (sin mes)',
    x.mes is null and x.importe = 50000 and x.cuotas = 0, coalesce(x.mes::text, 'sin mes') || ' ' || x.importe);

  -- Pagar $30.000 de deuda anterior, sin cuotas.
  m1 := movimientos_registrar('2026-12-08', v_banco, v_tarj, 30000, 'pago_tarjeta', null, null, 30000);
  insert into _r (caso, ok, detalle) values ('03 pagar $30.000 de deuda anterior: la tarjeta debe $20.000 y el banco baja $30.000',
    cuentas_saldo(v_tarj, '2026-12-31') = -20000 and cuentas_saldo(v_banco, '2026-12-31') = 970000 and tarjeta_deuda_anterior(v_tarj) = 20000,
    cuentas_saldo(v_tarj, '2026-12-31') || ' / ' || cuentas_saldo(v_banco, '2026-12-31') || ' / ' || tarjeta_deuda_anterior(v_tarj));
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-08', %L, %L, 25000, 'pago_tarjeta', null, null, 25000)$q$, v_banco, v_tarj));
  insert into _r (caso, ok, detalle) values ('04 más deuda anterior de la que queda: rechazado', e like 'De la deuda anterior de QA Esc G8Q Visa quedan%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-08', %L, %L, 1000, 'pago_tarjeta', null, null, 1000)$q$, v_banco, v_sin));
  insert into _r (caso, ok, detalle) values ('05 deuda anterior en una tarjeta que no tenía: rechazado', e like 'De la deuda anterior de QA Esc G8Q Master quedan%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-08', %L, %L, 1000, 'pago_tarjeta', null, null, -1000)$q$, v_banco, v_tarj));
  insert into _r (caso, ok, detalle) values ('06 deuda anterior negativa: rechazado', e like 'La deuda anterior que se paga no puede ser negativa%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-08', %L, %L, 1000, 'transferencia', null, null, 1000)$q$, v_banco, v_banco));
  insert into _r (caso, ok, detalle) values ('07 deuda anterior en algo que no es un pago de tarjeta: rechazado', e is not null, e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-08', %L, %L, 1000, 'pago_tarjeta', null, null, 0)$q$, v_banco, v_tarj));
  insert into _r (caso, ok, detalle) values ('08 sin cuotas ni deuda anterior: rechazado', e like 'Elegí las cuotas que paga el resumen%', e);

  -- Cuotas y deuda anterior en el mismo resumen.
  g := gastos_guardar(p_fecha => '2026-12-05', p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => v_prov,
    p_monto => 120000, p_forma_pago => 'Tarjeta de credito', p_observaciones => 'QA G8Q',
    p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G8Q"}'::jsonb);
  p := pagos_registrar(jsonb_build_object('fecha', '2026-12-05', 'forma', 'Tarjeta de credito', 'cuenta_id', v_tarj, 'importe', 120000, 'cuotas', 6),
                       jsonb_build_array(jsonb_build_object('gasto_id', g)));
  select id into c1 from tarjeta_cuotas where pago_id = p and nro = 1;
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-10', %L, %L, 30000, 'pago_tarjeta', null, array[%L]::uuid[], 20000)$q$, v_banco, v_tarj, c1));
  insert into _r (caso, ok, detalle) values ('09 importe distinto de cuotas más deuda anterior: rechazado',
    e like 'El importe (%) tiene que ser igual a las cuotas (%) más la deuda anterior (%)%', e);
  m2 := movimientos_registrar('2026-12-10', v_banco, v_tarj, 40000, 'pago_tarjeta', null, array[c1], 20000);
  insert into _r (caso, ok, detalle) values ('10 la cuota 1 más los $20.000 que quedaban: la deuda anterior queda en cero y sale de la agenda',
    tarjeta_deuda_anterior(v_tarj) = 0 and not exists (select 1 from tarjeta_resumenes() where cuenta_id = v_tarj and mes is null)
      and cuentas_saldo(v_tarj, '2026-12-31') = -100000 and cuentas_saldo(v_banco, '2026-12-31') = 930000,
    tarjeta_deuda_anterior(v_tarj) || ' / ' || cuentas_saldo(v_tarj, '2026-12-31') || ' / ' || cuentas_saldo(v_banco, '2026-12-31'));
  insert into _r (caso, ok, detalle) values ('11 el movimiento guarda cuánto fue de deuda anterior',
    (select deuda_anterior from movimientos_cuentas where id = m2) = 20000, null);

  -- Anular devuelve la deuda anterior (y libera la cuota).
  perform movimientos_anular(m2, 'QA G8Q');
  insert into _r (caso, ok, detalle) values ('12 anular ese pago devuelve los $20.000 de deuda anterior y la cuota',
    tarjeta_deuda_anterior(v_tarj) = 20000 and (select movimiento_id from tarjeta_cuotas where id = c1) is null, tarjeta_deuda_anterior(v_tarj)::text);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
