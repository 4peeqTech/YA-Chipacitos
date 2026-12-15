-- Down de 20261214100000_clientes_cuenta_corriente.sql.
-- Borra lo importado de Posberry y las aplicaciones de cobros (los cobros quedan).
begin;
drop function if exists public.cobros_quitar_aplicacion(uuid);
drop function if exists public.cobros_aplicar(uuid, jsonb);
drop function if exists public.cobros_registrar_y_aplicar(jsonb, jsonb, jsonb);
drop function if exists public._cobros_aplicar(uuid, jsonb);
drop function if exists public.posberry_sync_registrar(text, timestamptz, int, boolean, text, text, text, boolean, boolean);
drop function if exists public.posberry_ventas_aplicar(jsonb);
drop function if exists public.posberry_clientes_aplicar(jsonb);
drop view if exists public.v_clientes_cc;
drop view if exists public.v_facturas_venta;
drop function if exists public._factura_venta_pendiente(uuid);
drop table if exists public.posberry_sync;
drop table if exists public.cobros_aplicaciones;
drop table if exists public.facturas_venta;

drop policy if exists "cobros_lectura" on public.cobros;
create policy "cobros_lectura" on public.cobros for select to authenticated
  using ((select es_admin()) or (select _tesoreria_ver()));
drop policy if exists "clientes_lectura" on public.clientes;
create policy "clientes_lectura" on public.clientes for select to authenticated
  using ((select es_admin()) or (select _tesoreria_ver()));
-- Los clientes que se crearon desde Posberry y no tienen cobros.
delete from public.clientes c where c.posberry_id is not null and not exists (select 1 from public.cobros co where co.cliente_id = c.id);
drop index if exists public.clientes_posberry_id_key;
alter table public.clientes
  drop column if exists posberry_id, drop column if exists codigo, drop column if exists condicion_iva,
  drop column if exists credito, drop column if exists limite_credito, drop column if exists es_sucursal,
  drop column if exists posberry_actualizado;

drop function if exists public._clientes_cc_ver();
delete from public.persona_permisos where permiso = 'clientes.ver_cc';
delete from public.rol_permisos where permiso = 'clientes.ver_cc';
delete from public.permisos_catalogo where clave = 'clientes.ver_cc';
commit;
