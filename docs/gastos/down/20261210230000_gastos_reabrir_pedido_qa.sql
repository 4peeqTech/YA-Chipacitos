-- Down de 20261210230000_gastos_reabrir_pedido_qa: vuelve las funciones a 20261210220000.
-- Los permisos viejos de «Cerrar meses» que se borraron no se recuperan (no eran válidos).
begin;

create or replace function public.periodos_pedido_responder(p_id uuid, p_reabrir boolean, p_motivo text)
returns jsonb language plpgsql volatile security definer set search_path = public as $$
declare
  v_p      periodos_pedidos%rowtype;
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
begin
  if not _puede_reabrir_mes() then
    raise exception 'Solo quien tiene «Reabrir meses» responde estos pedidos.';
  end if;
  select * into v_p from periodos_pedidos where id = p_id;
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
      where id = p_id;
  end if;
  return jsonb_build_object('periodo', v_p.periodo, 'reabierto', p_reabrir,
                            'avisar', case when v_p.pedido_por is null then '[]'::jsonb else jsonb_build_array(v_p.pedido_por) end);
end $$;

create or replace function public._periodo_abierto(p_periodo text)
returns void language plpgsql volatile security definer set search_path = public as $$
begin
  if p_periodo is null then
    return;
  end if;
  -- El mismo lock que periodos_cerrar/reabrir, compartido: un cierre espera a lo que está en curso.
  perform pg_advisory_xact_lock_shared(hashtext('periodos:' || p_periodo));
  if _periodo_cerrado(p_periodo) then
    raise exception 'El mes % está cerrado: para cambiar algo de ese mes, pedí que lo reabran en Gastos › Cerrar mes.', p_periodo
      using errcode = 'P0001', hint = 'mes_cerrado';
  end if;
end $$;

delete from supabase_migrations.schema_migrations where version = '20261210230000';
commit;
