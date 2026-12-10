-- G9 · reabrir por pedido: ajustes del code review (QA del 10-12).
--   · Responder un pedido bloquea el mes y la fila: no pisa uno que se canceló o se aprobó en el medio.
--   · «Cerrar meses» es solo de Admin: se borran los permisos viejos de roles o personas que no lo son.
--   · El aviso de mes cerrado ya no le dice a cualquiera que lo pida: lo pide quien cierra los meses.

create or replace function public.periodos_pedido_responder(p_id uuid, p_reabrir boolean, p_motivo text)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_p      periodos_pedidos%rowtype;
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
begin
  if not _puede_reabrir_mes() then
    raise exception 'Solo quien tiene «Reabrir meses» responde estos pedidos.';
  end if;
  -- Un pedido a la vez: el lock del mes (el mismo que cerrar/reabrir) y la fila.
  select * into v_p from periodos_pedidos where id = p_id;
  if found then
    perform pg_advisory_xact_lock(hashtext('periodos:' || v_p.periodo));
    select * into v_p from periodos_pedidos where id = p_id for update;
  end if;
  if not found or v_p.estado <> 'pendiente' then
    raise exception 'El pedido ya no está pendiente. Recargá la página.';
  end if;
  if p_reabrir then
    perform _periodo_reabrir(v_p.periodo, coalesce(v_motivo, v_p.motivo));
  else
    if v_motivo is null then
      raise exception 'Contá por qué no se reabre: le llega a quien lo pidió.';
    end if;
    update periodos_pedidos
      set estado = 'rechazado', respondido_por = auth.uid(), respondido_en = now(), respuesta = v_motivo
      where id = p_id and estado = 'pendiente';
    if not found then
      raise exception 'El pedido ya no está pendiente. Recargá la página.';
    end if;
  end if;
  return jsonb_build_object('periodo', v_p.periodo, 'reabierto', p_reabrir,
                            'avisar', case when v_p.pedido_por is null then '[]'::jsonb else jsonb_build_array(v_p.pedido_por) end);
end $$;

delete from public.rol_permisos where permiso = 'gastos.cerrar_mes' and rol_key <> 'admin';
delete from public.persona_permisos pp
  using public.profiles pr
  where pp.persona_id = pr.id and pp.permiso = 'gastos.cerrar_mes' and pp.efecto = 'agregar' and pr.rol <> 'admin';

create or replace function public._periodo_abierto(p_periodo text)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if p_periodo is null then
    return;
  end if;
  -- El mismo lock que periodos_cerrar/reabrir, compartido: un cierre espera a lo que está en curso.
  perform pg_advisory_xact_lock_shared(hashtext('periodos:' || p_periodo));
  if _periodo_cerrado(p_periodo) then
    raise exception 'El mes % está cerrado: para cambiar algo de ese mes hay que reabrirlo (lo pide quien cierra los meses, en Gastos › Cerrar mes).', p_periodo
      using errcode = 'P0001', hint = 'mes_cerrado';
  end if;
end $$;
