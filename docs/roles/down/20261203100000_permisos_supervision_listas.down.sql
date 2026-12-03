-- Deshace 20261203100000_permisos_supervision_listas: las listas de Supervisión
-- vuelven a ser solo de Admin.

begin;

drop policy if exists "supervision_lugares_listas" on public.supervision_lugares;
create policy "supervision_lugares_admin" on public.supervision_lugares for all to authenticated
  using ((select es_admin())) with check ((select es_admin()));
drop policy if exists "supervision_bloques_listas" on public.supervision_bloques;
create policy "supervision_bloques_admin" on public.supervision_bloques for all to authenticated
  using ((select es_admin())) with check ((select es_admin()));
drop policy if exists "supervision_items_listas" on public.supervision_items;
create policy "supervision_items_admin" on public.supervision_items for all to authenticated
  using ((select es_admin())) with check ((select es_admin()));
drop policy if exists "supervision_parametros_listas" on public.supervision_parametros;
create policy "supervision_parametros_admin" on public.supervision_parametros for all to authenticated
  using ((select es_admin())) with check ((select es_admin()));

drop function if exists public.puede_editar_listas_supervision();

delete from public.persona_permisos where permiso = 'supervision.editar_listas';
delete from public.rol_permisos where permiso = 'supervision.editar_listas';
delete from public.permisos_catalogo where clave = 'supervision.editar_listas';

delete from supabase_migrations.schema_migrations where version = '20261203100000';

commit;
