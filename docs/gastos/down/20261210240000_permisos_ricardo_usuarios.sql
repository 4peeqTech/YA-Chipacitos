-- Down de 20261210240000_permisos_ricardo_usuarios.
begin;
delete from public.persona_permisos pp
  using public.profiles pr
  where pp.persona_id = pr.id and pr.nombre = 'Ricardo Cabrera'
    and pp.permiso in ('pantalla:usuarios', 'usuarios.gestionar') and pp.efecto = 'agregar';
delete from supabase_migrations.schema_migrations where version = '20261210240000';
commit;
