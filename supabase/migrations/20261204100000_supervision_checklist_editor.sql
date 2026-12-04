-- Editor del checklist de Supervisión (04-12).
--
-- Hasta ahora las secciones (supervision_bloques) y preguntas
-- (supervision_items) se cargaban con migraciones y la app solo las leía. Desde
-- Supervisión › Lugares › Checklist las edita Admin o quien tenga la acción
-- "Editar las listas de Supervisión" (puede_editar_listas_supervision, T9).
--
-- Se guarda por estas funciones y no escribiendo en las tablas, para que el
-- alta genere el ID, el orden quede consistente y "es otra pregunta" sea una
-- sola operación. Las políticas *_listas de T9 siguen como están.
--
-- Reglas de IDs de siempre (ver 20261111200000_supervision_v2_base):
-- - Las visitas guardan solo el ID de cada pregunta (respuestas, items_visibles,
--   pendientes_previos), nunca el texto.
-- - Corregir la redacción = mismo ID: las visitas anteriores muestran el texto nuevo.
-- - Cambiar lo que se controla = ID nuevo: la pregunta vieja se desactiva.
-- - No se borra nada: baja = activo false. Una pregunta desactivada deja de
--   verse en las visitas; las cerradas conservan su % guardado.
--
-- Los cambios valen para las visitas que empiezan desde ese momento: una visita
-- en curso ya guardó qué preguntas mostraba (items_visibles).

create or replace function public.supervision_checklist_exigir()
returns void
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not puede_editar_listas_supervision() then
    raise exception 'No tenés permiso para editar el checklist de Supervisión'
      using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.supervision_checklist_exigir() from public, anon;
grant execute on function public.supervision_checklist_exigir() to authenticated;

-- ID nuevo para una sección (s_…) o pregunta (p_…). Los de la carga original
-- (b1, p1, bn1…) no se tocan.
create or replace function public.supervision_checklist_nuevo_id(p_prefijo text)
returns text
language sql
volatile
set search_path = public
as $$
  select p_prefijo || '_' || substr(replace(gen_random_uuid()::text, '-', ''), 1, 8);
$$;
revoke all on function public.supervision_checklist_nuevo_id(text) from public, anon;

-- ── Secciones ─────────────────────────────────────────────────────────────
-- p_id null = alta (al final). Devuelve el ID.
create or replace function public.supervision_checklist_guardar_bloque(
  p_id text, p_titulo text, p_referencia text, p_tipos text[]
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_titulo text := btrim(coalesce(p_titulo, ''));
  v_ref    text := btrim(coalesce(p_referencia, ''));
  v_tipos  text[] := array(select distinct t from unnest(coalesce(p_tipos, '{}')) t order by t);
  v_id     text;
begin
  perform supervision_checklist_exigir();
  if v_titulo = '' then
    raise exception 'La sección necesita un título' using errcode = '22023';
  end if;
  if cardinality(v_tipos) = 0
     or not (v_tipos <@ array['sucursal', 'fabrica', 'deposito', 'mayorista']) then
    raise exception 'Elegí al menos un tipo de visita' using errcode = '22023';
  end if;

  if p_id is null then
    v_id := supervision_checklist_nuevo_id('s');
    insert into supervision_bloques (id, titulo, referencia, orden, tipos)
    values (v_id, v_titulo, v_ref,
            (select coalesce(max(orden), 0) + 10 from supervision_bloques b where b.tipos && v_tipos),
            v_tipos);
  else
    update supervision_bloques
    set titulo = v_titulo, referencia = v_ref, tipos = v_tipos
    where id = p_id
    returning id into v_id;
    if v_id is null then
      raise exception 'La sección no existe' using errcode = 'P0002';
    end if;
  end if;
  return v_id;
end;
$$;

-- ── Preguntas ─────────────────────────────────────────────────────────────
-- p_id null = alta al final de la sección. p_nueva (solo con p_id): es otra
-- pregunta; se desactiva la vieja y se crea una con ID nuevo en su lugar.
-- Cambiar de sección la manda al final de la sección nueva.
create or replace function public.supervision_checklist_guardar_item(
  p_id text, p_bloque_id text, p_texto text, p_condicion text, p_con_monto boolean, p_nueva boolean default false
)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_texto text := btrim(coalesce(p_texto, ''));
  v_cond  text := nullif(btrim(coalesce(p_condicion, '')), '');
  v_viejo supervision_items%rowtype;
  v_orden int;
  v_id    text;
begin
  perform supervision_checklist_exigir();
  if v_texto = '' then
    raise exception 'La pregunta necesita un texto' using errcode = '22023';
  end if;
  if not exists (select 1 from supervision_bloques where id = p_bloque_id) then
    raise exception 'La sección no existe' using errcode = 'P0002';
  end if;

  if p_id is not null then
    select * into v_viejo from supervision_items where id = p_id for update;
    if not found then
      raise exception 'La pregunta no existe' using errcode = 'P0002';
    end if;
  end if;

  v_orden := case
    when p_id is not null and v_viejo.bloque_id = p_bloque_id then v_viejo.orden
    else (select coalesce(max(orden), 0) + 10 from supervision_items where bloque_id = p_bloque_id)
  end;

  if p_id is null or coalesce(p_nueva, false) then
    if p_id is not null then
      update supervision_items set activo = false where id = p_id;
    end if;
    v_id := supervision_checklist_nuevo_id('p');
    insert into supervision_items (id, bloque_id, texto, orden, condicion, con_monto, parametro, activo)
    values (v_id, p_bloque_id, v_texto, v_orden, v_cond, coalesce(p_con_monto, false),
            case when p_id is not null then v_viejo.parametro end,
            true);
  else
    update supervision_items
    set bloque_id = p_bloque_id, texto = v_texto, orden = v_orden,
        condicion = v_cond, con_monto = coalesce(p_con_monto, false)
    where id = p_id
    returning id into v_id;
  end if;
  return v_id;
end;
$$;

-- ── Orden ─────────────────────────────────────────────────────────────────
-- p_ids: la lista que ve quien edita (las secciones de un tipo de visita, o
-- las preguntas de una sección), en el orden nuevo. Se reparten entre ellos
-- los mismos valores de orden que ya tenían, así no se mueven respecto de las
-- secciones de otros tipos. Si había valores repetidos, se separan.
create or replace function public.supervision_checklist_ordenar(p_clase text, p_ids text[])
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_ordenes int[];
  v_previo  int;
  v_valor   int;
  i         int;
begin
  perform supervision_checklist_exigir();
  if p_clase not in ('bloque', 'item') then
    raise exception 'Clase inválida' using errcode = '22023';
  end if;
  if p_ids is null or cardinality(p_ids) <> (select count(distinct x) from unnest(p_ids) x) then
    raise exception 'Lista inválida' using errcode = '22023';
  end if;

  if p_clase = 'bloque' then
    select array_agg(orden order by orden) into v_ordenes
    from supervision_bloques where id = any(p_ids);
  else
    select array_agg(orden order by orden) into v_ordenes
    from supervision_items where id = any(p_ids);
  end if;
  if coalesce(cardinality(v_ordenes), 0) <> cardinality(p_ids) then
    raise exception 'No existe lo que querés ordenar' using errcode = 'P0002';
  end if;

  for i in 1 .. cardinality(p_ids) loop
    v_valor := v_ordenes[i];
    if v_previo is not null and v_valor <= v_previo then
      v_valor := v_previo + 1;
    end if;
    v_previo := v_valor;
    if p_clase = 'bloque' then
      update supervision_bloques set orden = v_valor where id = p_ids[i];
    else
      update supervision_items set orden = v_valor where id = p_ids[i];
    end if;
  end loop;
end;
$$;

-- ── Activar / desactivar ──────────────────────────────────────────────────
create or replace function public.supervision_checklist_activar(p_clase text, p_id text, p_activo boolean)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  perform supervision_checklist_exigir();
  if p_clase = 'bloque' then
    update supervision_bloques set activo = coalesce(p_activo, true) where id = p_id;
  elsif p_clase = 'item' then
    update supervision_items set activo = coalesce(p_activo, true) where id = p_id;
  else
    raise exception 'Clase inválida' using errcode = '22023';
  end if;
  if not found then
    raise exception 'No existe lo que querés cambiar' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.supervision_checklist_guardar_bloque(text, text, text, text[]) from public, anon;
revoke all on function public.supervision_checklist_guardar_item(text, text, text, text, boolean, boolean) from public, anon;
revoke all on function public.supervision_checklist_ordenar(text, text[]) from public, anon;
revoke all on function public.supervision_checklist_activar(text, text, boolean) from public, anon;
grant execute on function public.supervision_checklist_guardar_bloque(text, text, text, text[]) to authenticated;
grant execute on function public.supervision_checklist_guardar_item(text, text, text, text, boolean, boolean) to authenticated;
grant execute on function public.supervision_checklist_ordenar(text, text[]) to authenticated;
grant execute on function public.supervision_checklist_activar(text, text, boolean) to authenticated;
