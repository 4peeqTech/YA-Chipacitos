-- Down de 20261204180000_nomenclador_fudo_por_local.
-- Devuelve los códigos de Fudo de San Lorenzo a nomenclador_externos (los
-- demás locales y las decisiones tomadas en la pestaña Fudo se pierden) y
-- borra las tablas y funciones nuevas.
begin;

alter table public.nomenclador_externos drop constraint nomenclador_externos_sistema_check;
alter table public.nomenclador_externos add constraint nomenclador_externos_sistema_check check (sistema in ('posberry', 'fudo'));
alter table public.nomenclador_externos alter column sistema drop default;

insert into public.nomenclador_externos (sistema, codigo, nombre, item_id, origen, created_at, updated_at)
select 'fudo', c.fudo_id, c.nombre, c.item_id, 'excel_marcos', c.primera_vez, coalesce(c.decidido_en, c.primera_vez)
from public.fudo_catalogo c
where c.local = 'YA! SAN LORENZO'
on conflict (sistema, codigo) do nothing;

drop function if exists public.nomenclador_fudo_sugerencias();
drop function if exists public.nomenclador_fudo_decidir(jsonb, text, uuid);
drop table if exists public.fudo_catalogo_locales;
drop table if exists public.fudo_catalogo;
drop function if exists public._fudo_nombre_base(text);
drop function if exists public._fudo_normalizar(text);

-- nomenclador_guardar_externo vuelve a aceptar Fudo: re-ejecutar su definición
-- de 20261029120000_nomenclador_mvp.sql (sección 7).

delete from supabase_migrations.schema_migrations where version = '20261204180000';
commit;
