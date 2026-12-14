-- Down de 20261214110000_posberry_conexiones.sql: borra las conexiones y sus secretos del Vault.
begin;
delete from vault.secrets where id in (select secret_id from public.posberry_conexiones);
drop function if exists public.posberry_conexiones_estado();
drop function if exists public.posberry_conexion_desconectar(uuid);
drop function if exists public.posberry_conexion_leer(text, text);
drop function if exists public.posberry_conexion_guardar(text, text, text, text, boolean, text);
drop table if exists public.posberry_conexiones;
commit;
