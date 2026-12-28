-- Solo para el ensayo (termina en ROLLBACK): unos gastos como los que manda Fudo, porque en producción todavía no
-- hay. Sirven para probar la clasificación, los vínculos de proveedor y la apertura. Entran como en la sincronización.
select set_config('request.jwt.claims', json_build_object('sub', pr.id, 'role', 'authenticated')::text, true)
from public.profiles pr where pr.nombre = 'Marcos Acosta' and pr.rol = 'admin' and pr.estado = 'activo';
create temp table ensayo_fudo on commit drop as
select public.gastos_fudo_aplicar('YA! SAN LORENZO', (
  select jsonb_agg(jsonb_build_object('fudo_id', 'ensayo-' || i, 'monto', 100, 'fecha', current_date - 2, 'descripcion', 'Ensayo de la salida',
    'categoria', null, 'proveedor', p, 'estado', 'PENDING', 'cancelado', false, 'pagos', '[]'::jsonb, 'vencimiento', null, 'forma', 'Cta. Cte.'))
  from unnest(array['Montecarlo', 'Montecarlo', 'Meso', 'Milkaut', 'Poliinsumos', 'MP Distribuidora', 'Fidani', 'Raviol', 'Cadeteria Interna', 'Mayorista Ya! Chipacitos'])
    with ordinality t(p, i)), false, 'boton') as r;
