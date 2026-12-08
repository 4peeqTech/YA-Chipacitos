-- Down de 20261208130000_gastos_maestros. Borra lo que agregó G2 (se pierden los
-- datos de razones sociales, clientes e historial).
-- proveedores_guardar: volver a aplicar la de 20261005190000_proveedores_archivar.sql.
begin;
delete from public.permisos_catalogo where clave in ('pantalla:unidades', 'pantalla:clientes', 'gastos.pagar', 'gastos.anular',
  'gastos.cerrar_mes', 'tesoreria.ver', 'tesoreria.gestionar');
do $$
declare t text;
begin
  foreach t in array array['gastos', 'gastos_pagos', 'proveedores', 'clientes', 'razones_sociales', 'locales_config', 'cajas'] loop
    execute format('drop trigger if exists %I on public.%I', t || '_historial', t);
  end loop;
end $$;
drop function if exists public.historial_registrar();
drop function if exists public._motivo(text);
drop table if exists public.historial_cambios;
drop function if exists public.clientes_alta_rapida(text, text);
drop table if exists public.clientes;
drop function if exists public.proveedores_alta_rapida(text, text, text);
drop trigger if exists proveedores_cuit_libre on public.proveedores;
drop function if exists public._proveedores_cuit_libre();
drop index if exists public.proveedores_cuit_activo_key;
alter table public.proveedores drop column if exists cuenta, drop column if exists plazo_dias,
  drop column if exists plazos_cuotas, drop column if exists a_revisar;
delete from public.locales_config where sucursal in ('YA! DEPOSITO', 'ADMINISTRACION')
  and not exists (select 1 from public.gastos g where g.local = locales_config.sucursal);
alter table public.locales_config drop column if exists razon_social_id, drop column if exists tipo;
drop table if exists public.razones_sociales;
drop function if exists public._cuit_valido(text);
drop function if exists public._cuit_normalizar(text);
delete from supabase_migrations.schema_migrations where version = '20261208130000';
commit;
