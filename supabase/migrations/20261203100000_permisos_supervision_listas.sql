-- Épica roles y permisos, T9 punto 2: acción "Editar las listas de Supervisión".
--
-- Antes, las listas del checklist (lugares, bloques, ítems y parámetros) solo las
-- editaba Admin (políticas *_admin con es_admin()). Ahora también quien tiene la
-- pantalla Supervisión y la acción supervision.editar_listas. Admin la tiene por
-- ser Admin (persona_tiene_permiso). Los lugares mayoristas siguen como estaban
-- (cualquiera que supervisa los da de alta y edita).
--
-- En los editores (Roles y ficha) la acción solo se ve con la pantalla tildada y
-- se destilda con ella (lib/permisos/editor.ts); acá, sin la pantalla, la acción
-- sola no alcanza.

insert into public.permisos_catalogo (clave, tipo, area, nombre, solo_admin)
values ('supervision.editar_listas', 'accion', 'administracion', 'Editar las listas de Supervisión', false)
on conflict (clave) do update set tipo = excluded.tipo, area = excluded.area, nombre = excluded.nombre, solo_admin = excluded.solo_admin;

create or replace function public.puede_editar_listas_supervision()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select puede_supervisar() and tiene_permiso('supervision.editar_listas');
$$;
revoke all on function public.puede_editar_listas_supervision() from public, anon;
grant execute on function public.puede_editar_listas_supervision() to authenticated;

drop policy if exists "supervision_lugares_admin" on public.supervision_lugares;
drop policy if exists "supervision_lugares_listas" on public.supervision_lugares;
create policy "supervision_lugares_listas" on public.supervision_lugares for all to authenticated
  using ((select puede_editar_listas_supervision())) with check ((select puede_editar_listas_supervision()));

drop policy if exists "supervision_bloques_admin" on public.supervision_bloques;
drop policy if exists "supervision_bloques_listas" on public.supervision_bloques;
create policy "supervision_bloques_listas" on public.supervision_bloques for all to authenticated
  using ((select puede_editar_listas_supervision())) with check ((select puede_editar_listas_supervision()));

drop policy if exists "supervision_items_admin" on public.supervision_items;
drop policy if exists "supervision_items_listas" on public.supervision_items;
create policy "supervision_items_listas" on public.supervision_items for all to authenticated
  using ((select puede_editar_listas_supervision())) with check ((select puede_editar_listas_supervision()));

drop policy if exists "supervision_parametros_admin" on public.supervision_parametros;
drop policy if exists "supervision_parametros_listas" on public.supervision_parametros;
create policy "supervision_parametros_listas" on public.supervision_parametros for all to authenticated
  using ((select puede_editar_listas_supervision())) with check ((select puede_editar_listas_supervision()));
