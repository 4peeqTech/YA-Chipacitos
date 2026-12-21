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
  round(extract(epoch from clock_timestamp() - (select t from ensayo_inicio))::numeric, 1) as segundos_en_la_base;
