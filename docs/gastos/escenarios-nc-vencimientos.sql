-- Escenarios: una nota de crédito tiene un solo vencimiento (20261211100000).
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-nc-vencimientos.sql
--
-- Antes de aplicar la migración: "begin;" + 20261211100000_gastos_nc_un_vencimiento.sql + este archivo sin su "begin;".
-- Usuario: qa-admin 37794588-426a-4699-85df-889b6b828e07.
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

create function pg_temp.gasto(p_prov uuid, p_monto numeric, p_fecha date, p_comp jsonb, p_venc jsonb default null)
returns uuid language sql as $$
  select gastos_guardar(p_fecha => p_fecha, p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => p_prov,
    p_monto => p_monto, p_forma_pago => 'Transferencia', p_observaciones => 'QA NC venc', p_comprobante => p_comp,
    p_vencimientos => p_venc);
$$;

-- "nro:fecha:importe" de cada vencimiento.
create function pg_temp.venc(p uuid) returns text language sql as $$
  select string_agg(nro || ':' || coalesce(fecha::text, '-') || ':' || importe, ' ' order by nro) from gastos_vencimientos where gasto_id = p;
$$;

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  v_prov uuid; v_banco uuid; nc1 uuid; nc2 uuid; f1 uuid; f2 uuid; x record; n int;
begin
  v_prov := proveedores_alta_rapida('QA NC Prov plazos', '20-99999997-3', '5.1.01.01');
  v_banco := cuentas_guardar(null, '{"nombre": "QA NC Banco", "tipo": "banco", "unidad": "YA! FABRICA", "saldo_inicial": 100000, "saldo_inicial_fecha": "2026-12-01"}'::jsonb);
  perform set_config('role', 'postgres', true);
  update proveedores set plazos_cuotas = '{30,60,90}' where id = v_prov;
  perform pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

  -- Una factura de ese proveedor sigue con sus tres vencimientos.
  f1 := pg_temp.gasto(v_prov, 121000, '2026-12-10', '{"tipo": "A", "numero": "1-100"}'::jsonb);
  insert into _r (caso, ok, detalle) values ('01 una factura de un proveedor con plazo 30/60/90 tiene 3 vencimientos',
    (select count(*) from gastos_vencimientos where gasto_id = f1) = 3, pg_temp.venc(f1));

  -- NC sin vencimientos: no toma el plazo del proveedor.
  nc1 := pg_temp.gasto(v_prov, 12100, '2026-12-10', '{"tipo": "NC", "numero": "1-200"}'::jsonb);
  insert into _r (caso, ok, detalle) values ('02 una NC de ese proveedor tiene un solo vencimiento: su fecha, el monto entero',
    pg_temp.venc(nc1) = '1:2026-12-10:12100.00', pg_temp.venc(nc1));

  -- NC con tres vencimientos (como los mandaba el formulario): igual queda uno.
  nc2 := pg_temp.gasto(v_prov, 12100, '2026-12-09', '{"tipo": "NC", "numero": "1-201"}'::jsonb,
    '[{"fecha": "2027-01-08", "importe": 4033.33}, {"fecha": "2027-02-07", "importe": 4033.33}, {"fecha": "2027-03-09", "importe": 4033.34}]'::jsonb);
  insert into _r (caso, ok, detalle) values ('03 una NC que llega con 3 vencimientos queda con uno',
    pg_temp.venc(nc2) = '1:2026-12-09:12100.00' and (select fecha_vencimiento from gastos where id = nc2) = date '2026-12-09', pg_temp.venc(nc2));

  -- Una factura sin pagos que se pasa a NC al editarla.
  f2 := pg_temp.gasto(v_prov, 6000, '2026-12-08', '{"tipo": "B", "numero": "1-300"}'::jsonb);
  insert into _r (caso, ok, detalle) values ('04a la factura arranca con 3 vencimientos', (select count(*) from gastos_vencimientos where gasto_id = f2) = 3, pg_temp.venc(f2));
  perform gastos_guardar(p_id => f2, p_fecha => '2026-12-08', p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => v_prov,
    p_monto => 6000, p_forma_pago => 'Transferencia', p_observaciones => 'QA NC venc', p_comprobante => '{"tipo": "NC", "numero": "1-300"}'::jsonb);
  insert into _r (caso, ok, detalle) values ('04 pasada a NC, queda con un solo vencimiento', pg_temp.venc(f2) = '1:2026-12-08:6000.00', pg_temp.venc(f2));

  -- Editar el monto de una NC: el vencimiento acompaña.
  perform gastos_guardar(p_id => nc1, p_fecha => '2026-12-10', p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => v_prov,
    p_monto => 10000, p_forma_pago => 'Transferencia', p_observaciones => 'QA NC venc', p_comprobante => '{"tipo": "NC", "numero": "1-200"}'::jsonb);
  insert into _r (caso, ok, detalle) values ('05 cambiar el monto de la NC mueve su vencimiento', pg_temp.venc(nc1) = '1:2026-12-10:10000.00', pg_temp.venc(nc1));

  -- En la agenda, cada NC es una sola fila «a favor» por el total.
  select count(*) into n from gastos_agenda() a where a.gasto_id in (nc1, nc2, f2);
  insert into _r (caso, ok, detalle) values ('06 en la agenda, cada NC es una sola fila', n = 3, n::text);
  select importe into x from gastos_agenda() a where a.gasto_id = nc2;
  insert into _r (caso, ok, detalle) values ('07 la fila de la NC es por el total, a favor', x.importe = -12100, x.importe::text);

  -- Pagar la factura con una NC: se aplica entera.
  perform pagos_registrar(jsonb_build_object('fecha', '2026-12-10', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 108900),
                          jsonb_build_array(jsonb_build_object('gasto_id', f1), jsonb_build_object('gasto_id', nc2)));
  select pagado, saldo into x from v_gastos where id = nc2;
  insert into _r (caso, ok, detalle) values ('08 la factura de 121.000 se paga con 108.900 y la NC de 12.100 entera',
    (select estado from gastos where id = f1) = 'Pagado' and (select estado from gastos where id = nc2) = 'Pagado' and x.saldo = 0,
    (select estado from gastos where id = f1) || ' / NC saldo ' || x.saldo);
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
