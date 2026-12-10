-- Escenarios del QA de G7: cheques de terceros únicos y una importación de Fudo por local a la vez.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh --yes -f docs/gastos/escenarios-g7-qa.sql
--
-- Antes de aplicar la migración: "begin;" + 20261210170000_gastos_cobros_qa.sql + este archivo sin su "begin;".
-- La carrera de verdad (dos sesiones) no se puede armar en una transacción: se prueba el índice,
-- el mensaje cuando el índice salta y que el lock esté en la función.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;

-- Un cheque de terceros en la cartera (como lo deja un cobro).
insert into cheques (tipo, numero, banco, importe, fecha_cobro, estado) values ('terceros', 'QA-U1', 'Banco QA', 100, '2026-12-20', 'en_cartera');

insert into _r (caso, ok, detalle) values
  ('01 el mismo banco y número otra vez (sin importar mayúsculas ni espacios): rechazado por el índice',
   pg_temp.err($q$insert into cheques (tipo, numero, banco, importe, fecha_cobro, estado) values ('echeq_terceros', ' QA-U1 ', ' banco qa ', 5, '2026-12-20', 'en_cartera')$q$)
     like 'duplicate key value violates unique constraint "cheques_terceros_numero_key"%', null),
  ('02 el mismo número en otro banco: entra',
   pg_temp.err($q$insert into cheques (tipo, numero, banco, importe, fecha_cobro, estado) values ('terceros', 'QA-U1', 'Otro Banco', 5, '2026-12-20', 'en_cartera')$q$) is null, null);

update cheques set estado = 'anulado' where numero = 'QA-U1' and banco = 'Banco QA';
insert into _r (caso, ok, detalle) values
  ('03 anulado el primero, el número se puede volver a cargar',
   pg_temp.err($q$insert into cheques (tipo, numero, banco, importe, fecha_cobro, estado) values ('terceros', 'QA-U1', 'Banco QA', 5, '2026-12-20', 'en_cartera')$q$) is null, null),
  ('04 los cheques propios no entran en el índice',
   pg_temp.err($q$insert into cheques (tipo, numero, banco, cuenta_id, pago_id, importe, fecha_cobro, estado)
     select 'propio', 'QA-U1', 'Banco QA', (select id from cajas limit 1), (select id from pagos limit 1), 5, '2026-12-20', 'entregado'$q$) is null, null),
  ('05 cobros_registrar traduce el choque del índice a un mensaje claro',
   pg_get_functiondef('public.cobros_registrar(jsonb, jsonb)'::regprocedure) like '%when unique_violation then%Uno de los cheques ya está cargado en otro cobro%', null),
  ('06 fudo_cobros_aplicar toma un lock por local',
   pg_get_functiondef('public.fudo_cobros_aplicar(text, date, date, jsonb, text)'::regprocedure) like '%pg_advisory_xact_lock(hashtext(''fudo_cobros:'' || p_local))%', null);

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
