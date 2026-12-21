-- Liquidación de apertura (salida de diciembre 2026). Da por pagadas las compras de los locales
-- a la fábrica hasta {{HASTA}} inclusive: eso ya se liquidó con el Excel (falta que Nico lo confirme).
-- Va DESPUÉS de traer los gastos de Fudo a producción (si no, no hay compras que saldar).
--
-- liquidacion_apertura() exige un Admin (es_admin() lee auth.uid()). Desde la consola no hay
-- usuario, así que la transacción toma la identidad de Marcos Acosta (Admin): la apertura y su
-- historial quedan a su nombre. scripts/salida-2026-12.sh apertura reemplaza {{HASTA}} y {{FIN}}.
begin;

select set_config('request.jwt.claims', json_build_object('sub', pr.id, 'role', 'authenticated')::text, true)
from public.profiles pr
where pr.nombre = 'Marcos Acosta' and pr.rol = 'admin' and pr.estado = 'activo';

do $$
begin
  if not public.es_admin() then
    raise exception 'La sesión no quedó como un Admin (¿cambió el nombre o el rol de Marcos Acosta?). No se hizo nada.';
  end if;
  if exists (select 1 from public.liquidaciones_locales where apertura and anulado_en is null) then
    raise exception 'Ya hay una liquidación de apertura vigente. No se hizo nada.';
  end if;
end $$;

create temp table apertura_resultado on commit drop as
select public.liquidacion_apertura('{{HASTA}}'::date, 'Liquidado con el Excel hasta el {{HASTA}}, antes de empezar a liquidar en el sistema') as r;

select r ->> 'locales' as locales, r ->> 'total' as total,
       (select json_agg(json_build_object('local', l.local, 'desde', l.desde, 'hasta', l.hasta, 'importe', p.importe) order by l.local)
          from public.liquidaciones_locales l join public.pagos p on p.id = l.pago_id
         where l.apertura and l.anulado_en is null) as detalle
from apertura_resultado;

{{FIN}};
