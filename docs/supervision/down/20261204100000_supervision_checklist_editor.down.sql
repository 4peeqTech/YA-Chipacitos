-- Deshace 20261204100000_supervision_checklist_editor: se borran las funciones
-- del editor. Las secciones y preguntas creadas o cambiadas desde la app quedan
-- como están (las visitas que las respondieron dependen de sus IDs).

begin;

drop function if exists public.supervision_checklist_guardar_bloque(text, text, text, text[]);
drop function if exists public.supervision_checklist_guardar_item(text, text, text, text, boolean, boolean);
drop function if exists public.supervision_checklist_ordenar(text, text[]);
drop function if exists public.supervision_checklist_activar(text, text, boolean);
drop function if exists public.supervision_checklist_nuevo_id(text);
drop function if exists public.supervision_checklist_exigir();

delete from supabase_migrations.schema_migrations where version = '20261204100000';

commit;
