-- Down de 20261210150000_gastos_cheques_qa: vuelve la política de 20261208130000.
begin;
drop policy if exists "historial_cambios_lectura" on public.historial_cambios;
create policy "historial_cambios_lectura" on public.historial_cambios for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')) or (select tiene_permiso('tesoreria.ver')));
delete from supabase_migrations.schema_migrations where version = '20261210150000';
commit;
