-- Cerrar mes: historial general de todos los meses (16-12).
-- Antes cada mes tenía su «Historial de cambios» plegado, donde «Alta» quería
-- decir que se cerró. Ahora una sola lista, lo más nuevo arriba, con lo que
-- pasó dicho en palabras: cerró, reabrió, pidió reabrir, no reabrió, canceló.
--
-- Cierres y reaperturas salen de historial_cambios (el trigger de periodos
-- guarda solo las columnas que cambiaron: «estado» aparece al cerrar y al
-- reabrir). Los pedidos salen de periodos_pedidos, que guarda todo.
-- Solo agrega una función: no cambia nada de lo que ya existe.

create or replace function public.periodos_historial()
returns table (en timestamptz, periodo text, evento text, quien text, motivo text, a_pedido_de text)
language plpgsql stable security definer set search_path = public as $$
begin
  if not (_puede_cerrar_mes() or _puede_reabrir_mes() or es_admin()) then
    raise exception 'No tenés permiso para ver los meses cerrados.';
  end if;
  return query
  with cambios as (
    select h.en, h.registro_id as periodo,
           case when h.despues->>'estado' = 'cerrado' then 'cerro' else 'reabrio' end as evento,
           h.usuario,
           case when h.despues->>'estado' = 'abierto' then coalesce(h.motivo, h.despues->>'motivo') end as motivo
    from historial_cambios h
    where h.tabla = 'periodos'
      and h.accion <> 'baja'
      and h.despues ? 'estado'
  ),
  eventos as (
    select c.en, c.periodo, c.evento, pu.nombre as quien, c.motivo,
           -- Reabierto aceptando un pedido: el pedido queda aprobado en la misma transacción.
           (select pp.nombre from periodos_pedidos p join profiles pp on pp.id = p.pedido_por
             where c.evento = 'reabrio' and p.periodo = c.periodo and p.estado = 'aprobado'
               and p.respondido_en between c.en - interval '5 seconds' and c.en + interval '5 seconds'
             limit 1) as a_pedido_de
    from cambios c
    left join profiles pu on pu.id = c.usuario
    union all
    select p.pedido_en, p.periodo, 'pidio', pp.nombre, p.motivo, null
    from periodos_pedidos p
    left join profiles pp on pp.id = p.pedido_por
    union all
    select p.respondido_en, p.periodo,
           case p.estado when 'rechazado' then 'no_reabrio' else 'cancelo' end,
           pr.nombre, case when p.estado = 'rechazado' then p.respuesta end, null
    from periodos_pedidos p
    left join profiles pr on pr.id = p.respondido_por
    where p.estado in ('rechazado', 'cancelado') and p.respondido_en is not null
  )
  select e.en, e.periodo, e.evento, e.quien, e.motivo, e.a_pedido_de
  from eventos e
  order by e.en desc
  limit 500;
end $$;

comment on function public.periodos_historial() is
  'Cerrar mes: cierres, reaperturas y pedidos de todos los meses, lo más nuevo arriba. evento: cerro | reabrio | pidio | no_reabrio | cancelo.';

revoke execute on function public.periodos_historial() from anon, public;
grant execute on function public.periodos_historial() to authenticated;
