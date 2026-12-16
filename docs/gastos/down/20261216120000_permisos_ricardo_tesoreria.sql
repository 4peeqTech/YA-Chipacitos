-- Down de 20261216120000_permisos_ricardo_tesoreria.sql: Ricardo deja de ver Tesorería.
begin;
delete from public.persona_permisos pp using public.profiles pr
where pp.persona_id = pr.id and pr.nombre = 'Ricardo Cabrera' and pp.permiso = 'tesoreria.ver' and pp.efecto = 'agregar';
commit;
