-- Escenarios de los ingresos en Tesorería (20261222160000). Corre contra DEV en una transacción que se descarta.
-- Para probar la migración antes de aplicarla, anteponerla:
--
--   cat supabase/migrations/20261222160000_tesoreria_ingresos.sql docs/gastos/escenarios-ingresos-tesoreria.sql > /tmp/x.sql
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f /tmp/x.sql
--
-- Usuarios: qa-tesoreria 77753cb5-… (rol de Ceci, gestiona Tesorería), qa-gerencia-directiva 77e9f130-… (solo mira).
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role, anon;
grant usage on sequence _r_n_seq to authenticated, service_role, anon;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
end $$;

-- Dos cuentas propias del escenario, con saldo inicial, para no depender de lo que haya en la base.
create temp table _c as select gen_random_uuid() as banco, gen_random_uuid() as caja;
grant select on _c to authenticated;
insert into cajas (id, nombre, tipo, saldo_inicial, saldo_inicial_fecha, activo)
select banco, 'QA escenario banco', 'banco', 1000, _hoy_ar() - 5, true from _c
union all select caja, 'QA escenario caja', 'efectivo', 0, _hoy_ar() - 5, true from _c;

set local role authenticated;

do $$
declare v_b uuid; v_k uuid; v_i uuid; v_i2 uuid; v_t uuid; v_err text; v_desc text; n int;
begin
  select banco, caja into v_b, v_k from _c;
  perform pg_temp.como('77753cb5-e303-4dbe-96c5-77e9b136798a');

  insert into _r (caso, ok, detalle) select '01 Saldo de partida del banco', cuentas_saldo(v_b, null) = 1000, cuentas_saldo(v_b, null)::text;

  v_i := ingresos_registrar(_hoy_ar() - 1, v_b, 500, '3.2.01.01', 'Aporte de prueba');
  insert into _r (caso, ok, detalle) select '02 Un aporte de 500 suma al saldo del banco', cuentas_saldo(v_b, null) = 1500, cuentas_saldo(v_b, null)::text;

  select descripcion into v_desc from cuentas_movimientos(v_b, _hoy_ar() - 5, _hoy_ar()) where documento_id = v_i;
  insert into _r (caso, ok, detalle) values ('03 En el detalle se lee el ingreso con su cuenta y nota',
    v_desc = 'Ingreso · Capital y aportes · Aporte de prueba', v_desc);

  v_i2 := ingresos_registrar(_hoy_ar(), v_k, 300, '2.4.01.02', null);
  insert into _r (caso, ok, detalle) select '04 Un préstamo del socio en efectivo suma a la caja', cuentas_saldo(v_k, null) = 300, cuentas_saldo(v_k, null)::text;

  -- Una transferencia común sigue funcionando y no se confunde con el ingreso.
  v_t := movimientos_registrar(_hoy_ar(), v_k, v_b, 100, 'deposito', null);
  insert into _r (caso, ok, detalle) select '05 Un depósito sigue restando de la caja y sumando al banco',
    cuentas_saldo(v_k, null) = 200 and cuentas_saldo(v_b, null) = 1600, cuentas_saldo(v_k, null) || ' / ' || cuentas_saldo(v_b, null);

  perform movimientos_anular(v_i, 'Prueba de anulación');
  insert into _r (caso, ok, detalle) select '06 El ingreso anulado deja de sumar', cuentas_saldo(v_b, null) = 1100, cuentas_saldo(v_b, null)::text;
  select count(*) into n from cuentas_movimientos(v_b, _hoy_ar() - 5, _hoy_ar()) where documento_id = v_i and anulado;
  insert into _r (caso, ok, detalle) values ('07 El ingreso anulado se sigue viendo en el detalle', n = 1, n::text);

  begin
    perform ingresos_registrar(_hoy_ar(), v_b, 100, '5.8.01.01', null);
    insert into _r (caso, ok, detalle) values ('08 Rechaza una cuenta de resultado', false, 'lo aceptó');
  exception when others then insert into _r (caso, ok, detalle) values ('08 Rechaza una cuenta de resultado', sqlerrm like 'Un ingreso es un aporte o un préstamo%', sqlerrm);
  end;
  begin
    perform ingresos_registrar(_hoy_ar(), v_b, 100, '3.2.01', null);
    insert into _r (caso, ok, detalle) values ('09 Rechaza una cuenta que no es imputable', false, 'lo aceptó');
  exception when others then insert into _r (caso, ok, detalle) values ('09 Rechaza una cuenta que no es imputable', sqlerrm like 'Un ingreso es un aporte o un préstamo%', sqlerrm);
  end;
  begin
    perform ingresos_registrar(_hoy_ar(), v_b, 100, null, null);
    insert into _r (caso, ok, detalle) values ('10 Pide la cuenta del plan', false, 'lo aceptó');
  exception when others then insert into _r (caso, ok, detalle) values ('10 Pide la cuenta del plan', sqlerrm like 'Elegí de dónde viene%', sqlerrm);
  end;
  begin
    perform ingresos_registrar(_hoy_ar() + 1, v_b, 100, '3.2.01.01', null);
    insert into _r (caso, ok, detalle) values ('11 Rechaza una fecha futura', false, 'lo aceptó');
  exception when others then insert into _r (caso, ok, detalle) values ('11 Rechaza una fecha futura', sqlerrm like 'La fecha no puede%', sqlerrm);
  end;
  begin
    perform ingresos_registrar(_hoy_ar(), v_b, 0, '3.2.01.01', null);
    insert into _r (caso, ok, detalle) values ('12 Rechaza importe cero', false, 'lo aceptó');
  exception when others then insert into _r (caso, ok, detalle) values ('12 Rechaza importe cero', sqlerrm like 'El importe%', sqlerrm);
  end;
  begin
    perform movimientos_registrar(_hoy_ar(), null, v_b, 100, 'ingreso', null);
    insert into _r (caso, ok, detalle) values ('13 El ingreso no entra por movimientos_registrar', false, 'lo aceptó');
  exception when others then insert into _r (caso, ok, detalle) values ('13 El ingreso no entra por movimientos_registrar', true, sqlerrm);
  end;

  -- Quien solo mira Tesorería no registra.
  perform pg_temp.como('77e9f130-1008-4934-97d1-08c859e7830b');
  begin
    perform ingresos_registrar(_hoy_ar(), v_b, 100, '3.2.01.01', null);
    insert into _r (caso, ok, detalle) values ('14 Gerencia Directiva no registra ingresos', false, 'lo aceptó');
  exception when others then insert into _r (caso, ok, detalle) values ('14 Gerencia Directiva no registra ingresos', sqlerrm like 'No tenés permiso%', sqlerrm);
  end;
end $$;

reset role;
-- La tabla no acepta un ingreso sin cuenta del plan ni una transferencia sin origen.
do $$
declare v_b uuid;
begin
  select banco into v_b from _c;
  begin
    insert into movimientos_cuentas (fecha, cuenta_origen, cuenta_destino, importe, tipo) values (_hoy_ar(), null, v_b, 10, 'transferencia');
    insert into _r (caso, ok, detalle) values ('15 La tabla rechaza una transferencia sin origen', false, 'la aceptó');
  exception when check_violation then insert into _r (caso, ok, detalle) values ('15 La tabla rechaza una transferencia sin origen', true, sqlerrm);
  end;
  begin
    insert into movimientos_cuentas (fecha, cuenta_origen, cuenta_destino, importe, tipo) values (_hoy_ar(), null, v_b, 10, 'ingreso');
    insert into _r (caso, ok, detalle) values ('16 La tabla rechaza un ingreso sin cuenta del plan', false, 'lo aceptó');
  exception when check_violation then insert into _r (caso, ok, detalle) values ('16 La tabla rechaza un ingreso sin cuenta del plan', true, sqlerrm);
  end;
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
