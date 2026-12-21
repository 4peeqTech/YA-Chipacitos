-- Salida de diciembre 2026: ajustes de permisos por persona que no van en una migración
-- (dependen de las cuentas reales de producción). Corre después de las migraciones, en la
-- misma transacción (scripts/salida-2026-12.sh aplicar / ensayar). Si una cuenta no está,
-- no hace nada; si ya tiene el permiso (por el rol o por su ficha), tampoco.

-- Gastos en efectivo de Goya e Ituzaingó (respuesta 14 de Nico, 18-12): cada local carga los
-- suyos desde Locales › Gastos. La caja de efectivo de cada local la crea Ceci en la calibración.
insert into public.persona_permisos (persona_id, permiso, efecto)
select pr.id, 'gastos.cargar_local', 'agregar'
from public.profiles pr
where pr.nombre in ('Suc Goya', 'Suc Ituzaingo') and pr.rol = 'local' and pr.estado = 'activo'
  and not exists (select 1 from public.rol_permisos rp where rp.rol_key = pr.rol and rp.permiso = 'gastos.cargar_local')
  and not exists (select 1 from public.persona_permisos pp where pp.persona_id = pr.id and pp.permiso = 'gastos.cargar_local');

-- Martín (mayorista) ve la cuenta corriente de los clientes (ESTADO.md, 14-12).
insert into public.persona_permisos (persona_id, permiso, efecto)
select pr.id, 'clientes.ver_cc', 'agregar'
from public.profiles pr
where pr.nombre = 'Martin Bernel' and pr.estado = 'activo'
  and not exists (select 1 from public.rol_permisos rp where rp.rol_key = pr.rol and rp.permiso = 'clientes.ver_cc')
  and not exists (select 1 from public.persona_permisos pp where pp.persona_id = pr.id and pp.permiso = 'clientes.ver_cc');
