-- Down de 20261215100000_tesoreria_proyeccion_iva.sql: borra las funciones de consulta
-- (Tesorería › Proyección y Gastos › Posición de IVA). No hay tablas ni datos que tocar.
begin;
drop function if exists public.tesoreria_proyeccion(date);
drop function if exists public.gastos_posicion_iva(text, text);
drop function if exists public.tesoreria_proyeccion_fuentes(date);
commit;
