-- Solo para el ensayo: después de copiar la configuración, dos facturas de Montecarlo se pagan juntas (R1).
create temp table ensayo_pago on commit drop as
select public.pagos_registrar(
  jsonb_build_object('fecha', current_date, 'forma', 'Transferencia', 'importe', 200,
                     'cuenta_id', (select id from public.cajas where nombre = 'Banco Santander')),
  (select jsonb_agg(jsonb_build_object('gasto_id', id, 'importe', 100)) from public.gastos where fudo_id in ('ensayo-1', 'ensayo-2')))::text as r;
