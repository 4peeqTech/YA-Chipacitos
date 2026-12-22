-- Reversión de 20261222200000_tablero_comportamiento.sql (T9).
-- El Resumen por local vuelve a necesitar el código anterior: revertir también el commit.
drop table if exists public.tablero_comportamiento;
delete from supabase_migrations.schema_migrations where version = '20261222200000';
