-- Datos de prueba de «Mixto», con la estructura ANTERIOR a 20261209180000. Los corre correr-g4-mixto.sh.
-- :caso es sin_uso, con_uso, pago_anulado o solo_repite. Cada caso con «Mixto» tiene un gemelo igual con
-- «Transferencia»: después de las migraciones los dos tienen que dar lo mismo.
select set_config('qa.caso', :'caso', true);
insert into auth.users (id) values ('00000000-0000-4000-8000-0000000000a1');
insert into profiles (id, nombre, rol, estado) values ('00000000-0000-4000-8000-0000000000a1', 'QA admin', 'admin', 'activo')
on conflict (id) do update set nombre = excluded.nombre, rol = excluded.rol, estado = excluded.estado;
insert into formas_pago (nombre) values ('Mixto') on conflict (nombre) do nothing;

create temp table _q as
select l.sucursal as local, l.caja_default as caja, 'SERVICIOS Y ESTRUCTURA'::text as rubro, 'ALQUILER'::text as categoria
from locales_config l where l.caja_default is not null order by l.orden limit 1;

do $$
declare v_caso text := current_setting('qa.caso'); v_forma text; v_id uuid;
begin
  foreach v_forma in array array['Mixto', 'Transferencia'] loop
    if v_caso in ('con_uso', 'pago_anulado') then
      insert into gastos (fecha, local, rubro, categoria, monto, forma_pago, estado, observaciones)
      select '2026-12-10', local, rubro, categoria, 1000,
             -- Pago anulado: el gasto ya se corrigió a otra forma y el pago viejo queda con «Mixto».
             case when v_caso = 'pago_anulado' then 'Transferencia' else v_forma end,
             case when v_caso = 'pago_anulado' then 'Pendiente de pago' else 'Pagado' end, 'QA ' || v_forma
      from _q returning id into v_id;
      insert into gastos_pagos (gasto_id, fecha, monto, forma_pago, caja, anulado_en, anulado_motivo)
      select v_id, '2026-12-10', 1000, v_forma, caja, case when v_caso = 'pago_anulado' then now() end,
             case when v_caso = 'pago_anulado' then 'QA' end from _q;
    end if;
    if v_caso = 'solo_repite' then
      insert into gastos_recurrentes (nombre, local, rubro, categoria, monto, forma_pago, dia_del_mes, desde, creado_por)
      select 'QA ' || v_forma, local, rubro, categoria, 1000, v_forma, 10, '2026-12-01', '00000000-0000-4000-8000-0000000000a1' from _q;
    end if;
  end loop;
end $$;
