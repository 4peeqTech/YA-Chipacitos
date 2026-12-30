-- Comprobaciones de «Mixto» con TODAS las migraciones pendientes ya corridas sobre la siembra
-- (escenarios-g4-mixto-siembra.sql). Los corre correr-g4-mixto.sh. Todo en una transacción que se descarta.
create temp table _r (n serial, caso text, ok boolean, detalle text);
select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-0000000000a1', 'role', 'authenticated')::text, true),
       set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-0000000000a1', true);
create temp table _c as select current_setting('qa.caso') as caso, (select id from cajas where nombre = (select caja from _q)) as caja;

-- 1. La forma.
insert into _r (caso, ok, detalle)
select 'Sin uso se borra; con uso queda apagada y con tipo transferencia',
       case when caso = 'sin_uso' then f.nombre is null else f.activo is false and f.tipo = 'transferencia' end,
       coalesce(f.tipo || ', ' || case when f.activo then 'activa' else 'apagada' end, 'borrada')
from _c left join formas_pago f on f.nombre = 'Mixto';
insert into _r (caso, ok) select 'Las demás formas siguen activas', bool_and(activo) from formas_pago where nombre not in ('Mixto', 'Liquidación');

-- 2. Lo cargado: igual que antes, e igual a su gemelo con Transferencia.
create temp table _g as
select g.id, g.observaciones, g.monto, g.forma_pago, g.estado, _gasto_pagado(g.id) as pagado, p.forma_pago as forma_del_pago, p.importe, p.anulado_en is not null as anulado
from gastos g left join gastos_pagos a on a.gasto_id = g.id left join pagos p on p.id = a.pago_id where g.observaciones like 'QA %';
insert into _r (caso, ok, detalle)
select 'El gasto y su pago no cambian',
       count(*) = 1 and bool_and(monto = 1000 and importe = 1000 and forma_del_pago = 'Mixto'
         and case when caso = 'con_uso' then forma_pago = 'Mixto' and estado = 'Pagado' and pagado = 1000 and not anulado
                  else forma_pago = 'Transferencia' and estado = 'Pendiente de pago' and pagado = 0 and anulado end),
       string_agg(forma_pago || ', ' || estado || ', pagado ' || pagado || ', pago ' || forma_del_pago, ' · ')
from _g, _c where observaciones = 'QA Mixto' and caso in ('con_uso', 'pago_anulado') having max(caso) is not null;
insert into _r (caso, ok, detalle)
select 'Recalcular el estado no lo cambia', bool_and(gastos_recalcular_estado(id) = estado), null from _g having count(*) > 0;
insert into _r (caso, ok)
select 'Mismos totales que su gemelo con Transferencia', count(distinct (monto, estado, pagado, importe, anulado)) = 1 from _g having count(*) > 0;

-- 3. Saldos: la caja del local es de efectivo. Un pago con tipo transferencia no la mueve y se avisa, con «Mixto» y con «Transferencia».
update cajas set saldo_inicial = 5000, saldo_inicial_fecha = '2026-12-01' where id = (select caja from _c);
insert into _r (caso, ok, detalle)
select 'Efectivo: el saldo no se mueve', cuentas_saldo(caja, '2026-12-31') = 5000, cuentas_saldo(caja, '2026-12-31')::text from _c;
insert into _r (caso, ok, detalle)
select 'Efectivo: el pago vivo aparece para revisar, igual que su gemelo', count(*) = 2 and count(distinct replace(motivo, forma_pago, '')) = 1, string_agg(motivo, ' · ')
from cuentas_pagos_sin_cuenta(), _c where caso = 'con_uso' having max(caso) is not null;
-- La misma cuenta, como banco: los dos pagos salen, 1.000 cada uno.
update cajas set tipo = 'banco' where id = (select caja from _c);
insert into _r (caso, ok, detalle)
select 'Banco: salen los dos pagos vivos', cuentas_saldo(caja, '2026-12-31') = case when caso = 'con_uso' then 3000 else 5000 end, cuentas_saldo(caja, '2026-12-31')::text from _c;

-- 4. El gasto que se repite crea el próximo aunque la forma esté apagada, y se paga con otra.
select gastos_generar_recurrentes('2027-01-01') from _c where caso = 'solo_repite';
create temp table _n as select g.id, r.nombre, g.periodo, g.forma_pago, g.estado, g.monto from gastos g join gastos_recurrentes r on r.id = g.recurrente_id where r.nombre like 'QA %';
insert into _r (caso, ok, detalle)
select 'Se repite: crea los dos meses, pendientes, con la forma que tenía', count(*) = 2 and bool_and(forma_pago = 'Mixto' and estado = 'Pendiente de pago' and monto = 1000), string_agg(periodo, ', ' order by periodo)
from _n, _c where caso = 'solo_repite' and nombre = 'QA Mixto' having max(caso) is not null;
insert into _r (caso, ok, detalle)
select 'Se repite: están en la Agenda, sin débito automático', count(*) = 2 and bool_and(a.debito_cuenta is null), count(*)::text
from gastos_agenda() a join _n n on n.id = a.gasto_id, _c where caso = 'solo_repite' and nombre = 'QA Mixto' having max(caso) is not null;
insert into _r (caso, ok, detalle)
select 'Se repite: la Proyección lo cuenta igual que a su gemelo', count(distinct t) = 1 and count(*) = 2, string_agg(nombre || ' ' || t, ' · ')
from (select r.nombre, count(*) || ' por ' || sum(f.importe) as t from tesoreria_proyeccion_fuentes('2027-03-31') f
      join gastos_recurrentes r on f.ref_id = r.id or f.ref_id in (select id from _n where nombre = r.nombre)
      where r.nombre like 'QA %' group by r.nombre) x, _c where caso = 'solo_repite' having max(caso) is not null;
do $$
declare v_n uuid; v_banco uuid := (select caja from _c);
begin
  if (select caso from _c) <> 'solo_repite' then return; end if;
  select id into v_n from _n where nombre = 'QA Mixto' order by periodo limit 1;
  perform pagos_registrar(jsonb_build_object('fecha', '2026-12-10', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', 1000),
                          jsonb_build_array(jsonb_build_object('gasto_id', v_n, 'monto', 1000)));
  insert into _r (caso, ok, detalle) select 'Se repite: se paga con Transferencia', estado = 'Pagado', estado from gastos where id = v_n;
exception when others then insert into _r (caso, ok, detalle) values ('Se repite: se paga con Transferencia', false, sqlerrm);
end $$;

-- 5. Corregir con Ceci: anular el pago con «Mixto» y pagar de nuevo por partes.
do $$
declare v_g uuid := (select id from _g where observaciones = 'QA Mixto'); v_banco uuid := (select caja from _c);
begin
  if (select caso from _c) <> 'con_uso' then return; end if;
  perform gastos_anular_pago((select id from gastos_pagos where gasto_id = v_g), 'QA: se carga como dos pagos');
  insert into _r (caso, ok, detalle) select 'Corregir: anular el pago deja el gasto pendiente', estado = 'Pendiente de pago', estado from gastos where id = v_g;
  perform pagos_registrar(jsonb_build_object('fecha', '2026-12-10', 'forma', 'Transferencia', 'cuenta_id', v_banco, 'importe', i),
                          jsonb_build_array(jsonb_build_object('gasto_id', v_g, 'monto', i))) from unnest(array[400, 600]) i;
  insert into _r (caso, ok, detalle) select 'Corregir: dos pagos lo dejan pagado', estado = 'Pagado' and _gasto_pagado(id) = 1000, estado from gastos where id = v_g;
exception when others then insert into _r (caso, ok, detalle) values ('Corregir el pago', false, sqlerrm);
end $$;

-- 6. Hueco conocido, no es una falla: las funciones no miran si la forma está apagada (las pantallas sí).
do $$
declare v_g uuid := (select id from _n where nombre = 'QA Mixto' order by periodo desc limit 1);
begin
  if v_g is null then return; end if;
  perform pagos_registrar(jsonb_build_object('fecha', '2026-12-10', 'forma', 'Mixto', 'cuenta_id', (select caja from _c), 'importe', 1000),
                          jsonb_build_array(jsonb_build_object('gasto_id', v_g, 'monto', 1000)));
  insert into _r (caso, detalle) values ('HUECO: pagos_registrar acepta una forma apagada si se la mandan', 'aceptó');
exception when others then insert into _r (caso, detalle) values ('HUECO: pagos_registrar y la forma apagada', 'rechazó: ' || sqlerrm);
end $$;

select case when ok then 'OK   ' when ok is null then 'INFO ' else 'FALLA' end || ' ' || (select caso from _c) || ' · ' || caso || coalesce(' (' || detalle || ')', '') from _r order by n;
