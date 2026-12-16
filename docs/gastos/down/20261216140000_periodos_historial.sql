-- Reversión de 20261216140000_periodos_historial.sql: solo agregó una función.
drop function if exists public.periodos_historial();
delete from supabase_migrations.schema_migrations where version = '20261216140000';
