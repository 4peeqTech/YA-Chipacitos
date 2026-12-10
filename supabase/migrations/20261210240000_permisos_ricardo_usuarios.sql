-- G9 · El dueño administra «Reabrir meses» (pedido del 10-12): Ricardo Cabrera (Gerencia
-- Directiva) recibe la pantalla Usuarios y «Gestionar usuarios y roles», así él mismo da o saca
-- «Reabrir meses». Solo puede dar lo que tiene (la base lo valida). Si no está, no hace nada.
insert into public.persona_permisos (persona_id, permiso, efecto)
select pr.id, x.permiso, 'agregar'
from public.profiles pr
cross join (values ('pantalla:usuarios'), ('usuarios.gestionar')) x(permiso)
where pr.nombre = 'Ricardo Cabrera' and pr.estado = 'activo'
  and not exists (select 1 from public.rol_permisos rp where rp.rol_key = pr.rol and rp.permiso = x.permiso)
  and not exists (select 1 from public.persona_permisos pp where pp.persona_id = pr.id and pp.permiso = x.permiso);
