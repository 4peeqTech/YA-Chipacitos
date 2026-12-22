-- Reversión de 20261222210000_liquidacion_control_posberry.sql (T10).
-- Se pierde el vínculo cliente → local que se haya corregido a mano. Revertir también el commit.
drop function if exists public.liquidacion_posberry(date);
drop trigger if exists clientes_local_sugerir on public.clientes;
drop function if exists public._clientes_local_sugerir();
drop function if exists public._cliente_local_sugerido(text);
alter table public.clientes drop column if exists local;
delete from supabase_migrations.schema_migrations where version = '20261222210000';
