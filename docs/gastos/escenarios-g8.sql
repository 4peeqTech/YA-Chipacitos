-- Escenarios de Gastos y pagos G8: tarjeta de crédito en cuotas y pago del resumen.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g8.sql
--
-- Antes de aplicar la migración: "begin;" + 20261210180000_gastos_tarjeta.sql + este archivo sin su "begin;".
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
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

create function pg_temp.gasto(p_prov uuid, p_monto numeric, p_fecha date) returns uuid language sql as $$
  select gastos_guardar(p_fecha => p_fecha, p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => p_prov,
    p_monto => p_monto, p_forma_pago => 'Tarjeta de credito', p_observaciones => 'QA G8',
    p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G8"}'::jsonb);
$$;

-- Compra con tarjeta: un pago con las cuotas.
create function pg_temp.compra(p_gasto uuid, p_tarjeta uuid, p_fecha date, p_cuotas int) returns uuid language sql as $$
  select pagos_registrar(jsonb_build_object('fecha', p_fecha, 'forma', 'Tarjeta de credito', 'cuenta_id', p_tarjeta,
    'importe', (select monto from gastos where id = p_gasto), 'cuotas', p_cuotas), jsonb_build_array(jsonb_build_object('gasto_id', p_gasto)));
$$;

create function pg_temp.cuotas(p_pago uuid) returns text language sql as $$
  select string_agg(nro || ':' || to_char(mes, 'YYYY-MM') || ':' || importe, ' ' order by nro) from tarjeta_cuotas where pago_id = p_pago;
$$;

insert into _r (caso, ok, detalle) values
  ('01 existen tarjeta_cuotas y el día de cierre de las cuentas',
   to_regclass('public.tarjeta_cuotas') is not null
     and exists (select 1 from information_schema.columns where table_name = 'cajas' and column_name = 'dia_cierre'), null);

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  v_banco uuid; v_tarj uuid; v_tarj2 uuid; v_prov uuid; g1 uuid; g2 uuid; g3 uuid; g4 uuid; p1 uuid; p2 uuid; p3 uuid; m uuid;
  c1 uuid; c2 uuid; e text; s numeric; n int; x record;
begin
  v_banco := cuentas_guardar(null, '{"nombre": "QA Esc G8 Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 1000000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_tarj  := cuentas_guardar(null, '{"nombre": "QA Esc G8 Visa", "tipo": "tarjeta", "unidad": "YA! FABRICA", "banco": "Banco QA", "saldo_inicial": 0, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  v_tarj2 := cuentas_guardar(null, '{"nombre": "QA Esc G8 Master", "tipo": "tarjeta", "unidad": "YA! FABRICA", "saldo_inicial": 0, "saldo_inicial_fecha": "2026-12-01", "dia_cierre": 20}'::jsonb);
  v_prov  := proveedores_alta_rapida('QA G8 Prov', '20-99999993-0', '5.1.01.01');

  -- Día de cierre: solo tarjetas, de 1 a 31.
  insert into _r (caso, ok, detalle) values ('02 la tarjeta guarda su día de cierre', (select dia_cierre from cajas where id = v_tarj2) = 20, null);
  e := pg_temp.err(format($q$select cuentas_guardar(%L, '{"dia_cierre": 0}'::jsonb)$q$, v_tarj2));
  insert into _r (caso, ok, detalle) values ('03 día de cierre fuera de 1 a 31: rechazado', e like 'El día de cierre va de 1 a 31%', e);
  perform cuentas_guardar(v_banco, '{"dia_cierre": 10}'::jsonb);
  insert into _r (caso, ok, detalle) values ('04 una cuenta que no es tarjeta no guarda día de cierre', (select dia_cierre from cajas where id = v_banco) is null, null);
  e := pg_temp.err(format($q$select cuentas_guardar(%L, '{"nombre": "QA Esc G8 Banco Renombrado"}'::jsonb)$q$, v_banco));
  insert into _r (caso, ok, detalle) values ('04b renombrar una cuenta anda (fallaba desde G5 por gastos_pagos.caja)',
    e is null and (select nombre from cajas where id = v_banco) = 'QA Esc G8 Banco Renombrado', e);

  -- $120.000 en 6 cuotas: gasto pagado e imputado entero a su mes; 6 cuotas de $20.000 desde el mes siguiente.
  g1 := pg_temp.gasto(v_prov, 120000, '2026-12-05');
  p1 := pg_temp.compra(g1, v_tarj, '2026-12-05', 6);
  insert into _r (caso, ok, detalle) values ('05 compra de $120.000 en 6 cuotas: el gasto queda Pagado e imputado entero a diciembre',
    (select estado = 'Pagado' and monto = 120000 and periodo = '2026-12' from gastos where id = g1), (select estado || ' ' || periodo from gastos where id = g1));
  insert into _r (caso, ok, detalle) values ('06 seis cuotas de $20.000, de enero a junio (sin día de cierre: desde el mes siguiente)',
    pg_temp.cuotas(p1) = '1:2027-01:20000.00 2:2027-02:20000.00 3:2027-03:20000.00 4:2027-04:20000.00 5:2027-05:20000.00 6:2027-06:20000.00',
    pg_temp.cuotas(p1));
  insert into _r (caso, ok, detalle) values ('07 la tarjeta queda en −$120.000 y el banco no se mueve',
    cuentas_saldo(v_tarj, '2026-12-31') = -120000 and cuentas_saldo(v_banco, '2026-12-31') = 1000000,
    cuentas_saldo(v_tarj, '2026-12-31') || ' / ' || cuentas_saldo(v_banco, '2026-12-31'));

  -- Redondeo en la última cuota y día de cierre.
  g2 := pg_temp.gasto(v_prov, 100000, '2026-12-05');
  p2 := pg_temp.compra(g2, v_tarj2, '2026-12-05', 3);
  insert into _r (caso, ok, detalle) values ('08 $100.000 en 3: el redondeo va en la última; antes del cierre (día 20) arranca en el mismo mes',
    pg_temp.cuotas(p2) = '1:2026-12:33333.33 2:2027-01:33333.33 3:2027-02:33333.34', pg_temp.cuotas(p2));
  g3 := pg_temp.gasto(v_prov, 5000, '2026-12-10');
  update gastos set fecha = '2026-12-10' where id = g3;
  p3 := pagos_registrar(jsonb_build_object('fecha', '2026-12-10', 'forma', 'Tarjeta de credito', 'cuenta_id', v_tarj2, 'importe', 5000),
                        jsonb_build_array(jsonb_build_object('gasto_id', g3)));
  insert into _r (caso, ok, detalle) values ('09 sin decir cuotas es una; el día 10 es antes del cierre del 20: diciembre',
    pg_temp.cuotas(p3) = '1:2026-12:5000.00', pg_temp.cuotas(p3));

  -- Validaciones de la compra.
  g4 := pg_temp.gasto(v_prov, 1000, '2026-12-05');
  e := pg_temp.err(format($q$select pg_temp.compra(%L, %L, '2026-12-05', 25)$q$, g4, v_tarj));
  insert into _r (caso, ok, detalle) values ('10 25 cuotas: rechazado', e like 'Las cuotas van de 1 a 24%', e);
  e := pg_temp.err(format($q$select pg_temp.compra(%L, %L, '2026-12-05', 0)$q$, g4, v_tarj));
  insert into _r (caso, ok, detalle) values ('11 0 cuotas: rechazado', e like 'Las cuotas van de 1 a 24%', e);
  e := pg_temp.err(format($q$select pg_temp.compra(%L, %L, '2026-12-05', 3)$q$, g4, v_banco));
  insert into _r (caso, ok, detalle) values ('12 con tarjeta desde un banco: rechazado', e like 'Con Tarjeta de credito la plata sale de una cuenta de tipo tarjeta%', e);
  e := pg_temp.err(format($q$select pagos_registrar('{"fecha": "2026-12-05", "forma": "Transferencia", "cuenta_id": "%s", "importe": 1000, "cuotas": 3}'::jsonb,
       '[{"gasto_id": "%s"}]'::jsonb)$q$, v_banco, g4));
  insert into _r (caso, ok, detalle) values ('13 cuotas con una forma que no es tarjeta: rechazado', e like 'Las cuotas son solo para pagos con tarjeta%', e);
  e := pg_temp.err(format($q$select gastos_guardar(p_fecha => '2026-12-05', p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01',
       p_proveedor_id => %L, p_monto => 1000, p_forma_pago => 'Tarjeta de credito', p_observaciones => 'QA G8',
       p_comprobante => '{"tipo": "sin_factura", "motivo": "QA G8"}'::jsonb,
       p_pago => '{"fecha_pago": "2026-12-05", "caja": "QA Esc G8 Visa", "cuenta_id": "%s"}'::jsonb)$q$, v_prov, v_tarj));
  insert into _r (caso, ok, detalle) values ('14 «Ya está pagado» con tarjeta: rechazado (va por Registrar pago, con las cuotas)',
    e like 'Con «Tarjeta de credito» se paga desde Registrar pago%', e);

  -- Lo que se debe de cada tarjeta, por mes.
  select string_agg(tarjeta || ' ' || to_char(mes, 'YYYY-MM') || ' ' || cuotas || ' ' || importe, ' | ' order by tarjeta, mes) into e
  from tarjeta_resumenes() where tarjeta like 'QA Esc G8%' and mes <= '2027-01-01';
  insert into _r (caso, ok, detalle) values ('15 resúmenes pendientes por tarjeta y mes',
    e = 'QA Esc G8 Master 2026-12 2 38333.33 | QA Esc G8 Master 2027-01 1 33333.33 | QA Esc G8 Visa 2027-01 1 20000.00', e);

  -- Pagar el resumen con la cuota 1: la tarjeta sube a −$100.000 y el banco baja $20.000.
  select id into c1 from tarjeta_cuotas where pago_id = p1 and nro = 1;
  select id into c2 from tarjeta_cuotas where pago_id = p1 and nro = 2;
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-10', %L, %L, 25000, 'pago_tarjeta', null, array[%L]::uuid[])$q$, v_banco, v_tarj, c1));
  insert into _r (caso, ok, detalle) values ('16 un importe distinto de la suma de las cuotas: rechazado',
    e like 'El importe (%) tiene que ser igual a la suma de las cuotas que paga (%)%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-10', %L, %L, 20000, 'pago_tarjeta', null, null)$q$, v_banco, v_tarj));
  insert into _r (caso, ok, detalle) values ('17 el pago del resumen sin cuotas: rechazado', e like 'Elegí las cuotas que paga el resumen%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-10', %L, %L, 20000, 'pago_tarjeta', null, array[%L]::uuid[])$q$, v_banco, v_tarj2, c1));
  insert into _r (caso, ok, detalle) values ('18 cuotas de otra tarjeta: rechazado', e like 'Las cuotas tienen que ser de QA Esc G8 Master%', e);
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-10', %L, %L, 20000, 'transferencia', null, null)$q$, v_banco, v_tarj));
  insert into _r (caso, ok, detalle) values ('19 una transferencia común a una tarjeta: rechazado', e like 'A una tarjeta solo entra el pago del resumen%', e);
  m := movimientos_registrar('2026-12-10', v_banco, v_tarj, 20000, 'pago_tarjeta', null, array[c1]);
  insert into _r (caso, ok, detalle) values ('20 pagar el resumen con la cuota 1: la tarjeta sube a −$100.000 y el banco baja $20.000',
    cuentas_saldo(v_tarj, '2026-12-31') = -100000 and cuentas_saldo(v_banco, '2026-12-31') = 980000
      and (select movimiento_id from tarjeta_cuotas where id = c1) = m,
    cuentas_saldo(v_tarj, '2026-12-31') || ' / ' || cuentas_saldo(v_banco, '2026-12-31'));
  e := pg_temp.err(format($q$select movimientos_registrar('2026-12-10', %L, %L, 20000, 'pago_tarjeta', null, array[%L]::uuid[])$q$, v_banco, v_tarj, c1));
  insert into _r (caso, ok, detalle) values ('21 una cuota ya paga no se paga dos veces', e like 'La cuota 1 de 6 de QA G8 Prov ya está paga%', e);
  insert into _r (caso, ok, detalle) values ('22 la cuota paga sale de los resúmenes pendientes',
    not exists (select 1 from tarjeta_resumenes() where tarjeta = 'QA Esc G8 Visa' and mes = '2027-01-01'), null);
  insert into _r (caso, ok, detalle) values ('23 la ficha del gasto trae las cuotas con su estado',
    (select jsonb_array_length(pago_cuotas) = 6 and (pago_cuotas->0->>'pagada')::boolean and not (pago_cuotas->1->>'pagada')::boolean
     from v_gastos_pagos where gasto_id = g1 limit 1), (select pago_cuotas::text from v_gastos_pagos where gasto_id = g1 limit 1));

  -- Anular el consumo con una cuota pagada: rechazado. Anulado el resumen, las cuotas se liberan.
  e := pg_temp.err(format($q$select pagos_anular(%L, 'QA G8')$q$, p1));
  insert into _r (caso, ok, detalle) values ('24 anular el consumo con una cuota pagada: rechazado', e like 'Primero anulá el pago del resumen%', e);
  perform movimientos_anular(m, 'QA G8 resumen mal cargado');
  insert into _r (caso, ok, detalle) values ('25 anular el pago del resumen libera la cuota y la tarjeta vuelve a −$120.000',
    (select movimiento_id from tarjeta_cuotas where id = c1) is null and cuentas_saldo(v_tarj, '2026-12-31') = -120000
      and cuentas_saldo(v_banco, '2026-12-31') = 1000000, cuentas_saldo(v_tarj, '2026-12-31')::text);
  perform pagos_anular(p1, 'QA G8 compra anulada');
  insert into _r (caso, ok, detalle) values ('26 anulado el consumo: sin cuotas, el gasto pendiente y la tarjeta en cero',
    not exists (select 1 from tarjeta_cuotas where pago_id = p1) and (select estado from gastos where id = g1) = 'Pendiente de pago'
      and cuentas_saldo(v_tarj, '2026-12-31') = 0, cuentas_saldo(v_tarj, '2026-12-31')::text);

  -- Las cuotas pendientes de una tarjeta, para Pagar resumen.
  select count(*), sum(importe) into n, s from tarjeta_cuotas_pendientes(v_tarj2);
  insert into _r (caso, ok, detalle) values ('27 las cuotas pendientes de la tarjeta, con su compra', n = 4 and s = 105000,
    n || ' / ' || s);
  select * into x from tarjeta_cuotas_pendientes(v_tarj2) order by mes, nro limit 1;
  insert into _r (caso, ok, detalle) values ('28 cada cuota dice de cuál compra es (proveedor y «1 de 3»)',
    x.proveedor = 'QA G8 Prov' and x.nro = 1 and x.de = 3, x.proveedor || ' ' || x.nro || '/' || x.de);
end $$;

-- Sin permiso.
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
do $$
declare
  e text;
begin
  e := pg_temp.err($q$select * from tarjeta_resumenes()$q$);
  insert into _r (caso, ok, detalle) values ('29 sin permiso: no ve los resúmenes de tarjeta', e like 'No tenés permiso%', e);
  insert into _r (caso, ok, detalle) values ('30 sin permiso: no ve las cuotas', (select count(*) from tarjeta_cuotas) = 0, null);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
