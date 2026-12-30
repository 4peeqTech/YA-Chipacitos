-- Verificación del ensayo (salida de diciembre 2026): una sola fila con lo que tiene que haber
-- quedado antes del rollback. La usa scripts/salida-2026-12.sh ensayar.
select
  (select count(*) from supabase_migrations.schema_migrations) as migraciones_aplicadas,
  (select max(version) from supabase_migrations.schema_migrations) as ultima_migracion,
  (select rol from public.profiles where nombre = 'Cecilia Cabrera') as rol_ceci,
  (select rol from public.profiles where nombre = 'Marcos Acosta') as rol_marcos,
  (select string_agg(pp.permiso, ', ' order by pp.permiso) from public.persona_permisos pp
     join public.profiles pr on pr.id = pp.persona_id where pr.nombre = 'Ricardo Cabrera') as ajustes_ricardo,
  (select string_agg(pr.nombre || ' → ' || pp.permiso, ', ' order by pr.nombre) from public.persona_permisos pp
     join public.profiles pr on pr.id = pp.persona_id where pp.permiso in ('gastos.cargar_local', 'clientes.ver_cc')) as permisos_salida,
  (select count(*) from public.formas_pago where tipo = 'liquidacion') as forma_liquidacion,
  (select codigo || ' ' || nombre from public.plan_cuentas where codigo = '1.4.01.03') as cuenta_credito_fiscal,
  (select count(*) from public.plan_cuentas where uso_gastos = 'compra_interna') as cuentas_compra_interna,
  (select count(*) from public.locales_config where tiene_fudo) as locales_con_fudo,
  (select r::text from apertura_resultado) as apertura,
  (select count(*) from public.gastos) as gastos,
  -- Lo que ya estaba cargado antes de las migraciones: tiene que decir 0 cambiados.
  (select count(*) || ' de antes, ' || count(*) filter (where g.id is null or (g.monto, g.forma_pago, g.estado) is distinct from (e.monto, e.forma_pago, e.estado)
       or e.pagado <> coalesce((select sum(a.monto) from public.gastos_pagos a join public.pagos p on p.id = a.pago_id where a.gasto_id = e.id and p.anulado_en is null), 0)) || ' cambiados'
     from ensayo_antes e left join public.gastos g on g.id = e.id) as gastos_de_antes,
  (select coalesce((select 'queda ' || case when activo then 'ACTIVA' else 'apagada' end || ', tipo ' || tipo from public.formas_pago where nombre = 'Mixto'), 'borrada')
     || '; la usan ' || (select count(*) from public.gastos where forma_pago = 'Mixto') || ' gastos, ' || (select count(*) from public.pagos where forma_pago = 'Mixto') || ' pagos y '
     || (select count(*) from public.gastos_recurrentes where forma_pago = 'Mixto') || ' que se repiten') as forma_mixto,
  -- T11 y R1, sobre los gastos de ejemplo de ensayo-fudo.sql.
  (select r::text from ensayo_fudo) as fudo_de_ejemplo,
  (select string_agg(g.fudo_proveedor || ' → ' || coalesce(p.nombre, 'sin proveedor'), ' · ' order by g.fudo_id)
     from public.gastos g left join public.proveedores p on p.id = g.proveedor_id where g.fudo_id like 'ensayo-%') as proveedores_de_fudo,
  (select count(*) || ' gastos en ' || count(distinct a.pago_id) || ' pago' from public.gastos_pagos a join public.gastos g on g.id = a.gasto_id
     where g.fudo_id in ('ensayo-1', 'ensayo-2')) as montecarlo_pagado_junto,
  (select string_agg(nombre || ' (' || coalesce(tipo, '?') || ', ' || coalesce(unidad, 'sin unidad') || case when saldo_inicial is null then '' else ', con saldo' end || ')', ' · ' order by nombre)
     from public.cajas where activo) as cuentas,
  (select string_agg(l.sucursal || ' → ' || coalesce(z.nombre, '—'), ' · ' order by l.orden) from public.locales_config l
     left join public.razones_sociales z on z.id = l.razon_social_id where l.activo) as razones_por_unidad,
  (select json_agg(que || ': ' || detalle order by n) from config_cambios) as config,
  round(extract(epoch from clock_timestamp() - (select t from ensayo_inicio))::numeric, 1) as segundos_en_la_base;
