-- R3 (reunión con Ceci, 23-12): pagar por cuota, con un cheque por cuota. Sin migración: prueba que
-- pagos_registrar ya lo soporta y que la Proyección cuenta cada importe una sola vez.
-- Corre contra la base de prueba en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -o csv -f docs/gastos/escenarios-pago-por-cuota.sql
--
-- Usuario: qa-admin 37794588-426a-4699-85df-889b6b828e07.
begin;
set local lock_timeout = '5s';
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated;
grant usage on sequence _r_n_seq to authenticated;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

-- Lo que la Proyección cuenta de este gasto y de sus cheques: «tipo fecha importe», en orden.
create function pg_temp.proy(p_gasto uuid, p_banco uuid) returns text language sql as $$
  select coalesce(string_agg(f.tipo || ' ' || f.fecha || ' ' || round(f.importe, 2), ' | ' order by f.fecha, f.tipo), '')
  from tesoreria_proyeccion_fuentes(_hoy_ar() + 120) f
  where (f.tipo = 'vencimiento' and f.ref_id = p_gasto)
     or (f.tipo = 'cheque_propio' and f.ref_id in (select id from cheques where cuenta_id = p_banco))
$$;
create function pg_temp.proy_total(p_gasto uuid, p_banco uuid) returns numeric language sql as $$
  select coalesce(sum(f.importe), 0)
  from tesoreria_proyeccion_fuentes(_hoy_ar() + 120) f
  where (f.tipo = 'vencimiento' and f.ref_id = p_gasto)
     or (f.tipo = 'cheque_propio' and f.ref_id in (select id from cheques where cuenta_id = p_banco))
$$;

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  h date := _hoy_ar(); v_banco uuid; v_prov uuid; g uuid; p uuid; t text; e text;
  c1 text; c2 text; c3 text;
begin
  v_banco := cuentas_guardar(null, jsonb_build_object('nombre', 'QA Esc R3 Banco', 'tipo', 'banco', 'unidad', 'YA! FABRICA', 'saldo_inicial', 1000000, 'saldo_inicial_fecha', h));
  select id into v_prov from proveedores where estado = 'activo' order by nombre limit 1;
  g := gastos_guardar(p_fecha => h, p_local => 'YA! FABRICA', p_cuenta => '5.1.01.01', p_proveedor_id => v_prov, p_monto => 65913,
    p_forma_pago => 'Transferencia', p_observaciones => 'QA R3', p_comprobante => '{"tipo": "sin_factura", "motivo": "QA R3"}'::jsonb,
    p_vencimientos => jsonb_build_array(jsonb_build_object('fecha', h + 24, 'importe', 50000),
      jsonb_build_object('fecha', h + 44, 'importe', 5000), jsonb_build_object('fecha', h + 87, 'importe', 10913)));
  c1 := (h + 24) || ' 50000.00'; c2 := (h + 44) || ' 5000.00'; c3 := (h + 87) || ' 10913.00';

  t := pg_temp.proy(g, v_banco);
  insert into _r (caso, ok, detalle) values ('01 sin pagar: las tres cuotas, una vez cada una',
    t = 'vencimiento ' || c1 || ' | vencimiento ' || c2 || ' | vencimiento ' || c3, t);

  -- Solo la primera cuota, con un cheque.
  p := pagos_registrar(jsonb_build_object('fecha', h, 'forma', 'Cheque', 'cuenta_id', v_banco, 'importe', 50000,
      'cheques', jsonb_build_array(jsonb_build_object('numero', 'QA-R3-1', 'fecha_cobro', h + 24, 'importe', 50000))),
    jsonb_build_array(jsonb_build_object('gasto_id', g, 'monto', 50000)));
  t := pg_temp.proy(g, v_banco);
  insert into _r (caso, ok, detalle) values ('02 pagada la primera: pasa de vencimiento a cheque, sin duplicarse',
    t = 'cheque_propio ' || c1 || ' | vencimiento ' || c2 || ' | vencimiento ' || c3, t);
  insert into _r (caso, ok, detalle) select '03 la ficha: cuota 1 pagada, 2 y 3 sin pagar',
    string_agg(v.nro || ':' || round(v.saldo, 2), ' ' order by v.nro) = '1:0.00 2:5000.00 3:10913.00', string_agg(v.nro || ':' || v.saldo, ' ' order by v.nro)
    from gastos_vencimientos_saldo(g) v;
  insert into _r (caso, ok, detalle) select '04 el gasto queda Parcial', estado = 'Parcial', estado from gastos where id = g;
  perform pagos_anular(p, 'QA R3');
  t := pg_temp.proy(g, v_banco);
  insert into _r (caso, ok, detalle) values ('05 anulado: vuelven las tres cuotas y el cheque no cuenta',
    t = 'vencimiento ' || c1 || ' | vencimiento ' || c2 || ' | vencimiento ' || c3, t);

  -- Las tres juntas, con tres cheques.
  p := pagos_registrar(jsonb_build_object('fecha', h, 'forma', 'Cheque', 'cuenta_id', v_banco, 'importe', 65913,
      'cheques', jsonb_build_array(jsonb_build_object('numero', 'QA-R3-11', 'fecha_cobro', h + 24, 'importe', 50000),
        jsonb_build_object('numero', 'QA-R3-12', 'fecha_cobro', h + 44, 'importe', 5000),
        jsonb_build_object('numero', 'QA-R3-13', 'fecha_cobro', h + 87, 'importe', 10913))),
    jsonb_build_array(jsonb_build_object('gasto_id', g, 'monto', 65913)));
  t := pg_temp.proy(g, v_banco);
  insert into _r (caso, ok, detalle) values ('06 tres cuotas con tres cheques: solo los cheques, en la fecha de cada cuota',
    t = 'cheque_propio ' || c1 || ' | cheque_propio ' || c2 || ' | cheque_propio ' || c3, t);
  insert into _r (caso, ok, detalle) values ('07 el total proyectado es el del gasto', pg_temp.proy_total(g, v_banco) = 65913, pg_temp.proy_total(g, v_banco)::text);
  insert into _r (caso, ok, detalle) select '08 un pago, tres cheques, gasto Pagado',
    (select count(*) from cheques where pago_id = p) = 3 and estado = 'Pagado', estado from gastos where id = g;
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
