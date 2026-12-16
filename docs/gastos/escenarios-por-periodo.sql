-- Escenarios de 20261216100000_gastos_por_periodo (begin … rollback; no cambia nada).
-- Un gasto con fecha de noviembre imputado a octubre suma en octubre y no en noviembre:
-- en la lista, en los totales y en el Resumen por local. Un rango parcial cuenta el mes entero.
begin;
create temp table _r (caso text, ok boolean, detalle text);
grant all on _r to authenticated;
select set_config('request.jwt.claims', json_build_object('sub', (select id from profiles where rol = 'admin' and estado = 'activo' limit 1), 'role', 'authenticated')::text, true);

create temp table _g as
select g.id, g.monto from gastos g
where g.fecha between '2026-11-01' and '2026-11-30' and g.estado <> 'Anulado' and not g.en_espera and g.local is not null
  and not exists (select 1 from gastos_reparto r where r.gasto_id = g.id)
order by g.monto desc limit 1;
grant all on _g to authenticated;

insert into _r select 'antes: está en la lista de noviembre', exists (select 1 from gastos_listar('2026-11-01', '2026-11-30') l where l.id = (select id from _g)), null;
create temp table _t as select
  (gastos_resumen('2026-10-01', '2026-10-31') ->> 'gastos_periodo')::int oct,
  (gastos_resumen('2026-11-01', '2026-11-30') ->> 'gastos_periodo')::int nov;
grant all on _t to authenticated;

-- Imputarlo a octubre (sin pasar por los controles de mes cerrado: es un escenario).
set local session_replication_role = replica;
update gastos set periodo = '2026-10' where id = (select id from _g);
set local session_replication_role = origin;
set local role authenticated;

insert into _r select 'en la lista de octubre', exists (select 1 from gastos_listar('2026-10-01', '2026-10-31') l where l.id = (select id from _g)), null;
insert into _r select 'no en la lista de noviembre', not exists (select 1 from gastos_listar('2026-11-01', '2026-11-30') l where l.id = (select id from _g)), null;
insert into _r select 'rango parcial 10/10–20/10 lo incluye', exists (select 1 from gastos_listar('2026-10-10', '2026-10-20') l where l.id = (select id from _g)), null;
insert into _r select 'totales: octubre suma uno más',
  (gastos_resumen('2026-10-01', '2026-10-31') ->> 'gastos_periodo')::int = (select oct from _t) + 1,
  (gastos_resumen('2026-10-01', '2026-10-31') ->> 'gastos_periodo') || ' vs ' || (select oct from _t);
insert into _r select 'totales: noviembre suma uno menos',
  (gastos_resumen('2026-11-01', '2026-11-30') ->> 'gastos_periodo')::int = (select nov from _t) - 1,
  (gastos_resumen('2026-11-01', '2026-11-30') ->> 'gastos_periodo') || ' vs ' || (select nov from _t);
insert into _r select 'resumen por local: período 2026-10', (select bool_and(periodo = '2026-10') from v_gastos_costo_unidad where gasto_id = (select id from _g)), null;
insert into _r select 'gasto viejo sin período usa el mes de su fecha',
  (select bool_and(c.periodo = to_char(c.fecha::timestamp, 'YYYY-MM')) from v_gastos_costo_unidad c join gastos g on g.id = c.gasto_id where g.periodo is null), null;
insert into _r select 'en espera sigue sin filtro de fechas',
  (select count(*) from gastos_listar('2026-10-01', '2026-10-31', 'espera')) = (select count(*) from gastos_listar(null, null, 'espera')), null;

select caso, ok, detalle from _r;
rollback;
