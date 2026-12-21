-- El motivo de «sin factura» es opcional (22-12, reunión con Nico del 21-12).
-- 20261222100000 lo sacó de gastos_guardar, pero la tabla todavía lo exigía con un check:
-- cualquier gasto sin factura y sin motivo fallaba al guardarse (lo encontró la prueba de T3).
-- Down: volver a crear el check de 20261208140000_gastos_carga.sql (líneas 44-46).
alter table public.gastos drop constraint if exists gastos_sin_factura_motivo_check;
