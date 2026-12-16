-- Pedido de Santiago (16-12): Ricardo Cabrera (Gerencia Directiva) ve Tesorería, para mirar la
-- Proyección de fondos y la Posición de IVA. «Ver cuentas, saldos, cheques y cobros» (tesoreria.ver)
-- es solo lectura: también le abre Cuentas, Cheques, Cobros, Clientes y Medios de Fudo sin poder
-- registrar nada. Va como ajuste de su ficha, no en el rol. Si no está (otra base), no hace nada.
insert into public.persona_permisos (persona_id, permiso, efecto)
select pr.id, 'tesoreria.ver', 'agregar'
from public.profiles pr
where pr.nombre = 'Ricardo Cabrera' and pr.estado = 'activo'
  and not exists (select 1 from public.rol_permisos rp where rp.rol_key = pr.rol and rp.permiso = 'tesoreria.ver')
  and not exists (select 1 from public.persona_permisos pp where pp.persona_id = pr.id and pp.permiso = 'tesoreria.ver');
