-- Escenarios de 20261231160000_formas_pago_apagadas.sql. Va dentro de una transacción que se descarta:
--   psql <base> -X -q -v ON_ERROR_STOP=1 -c begin [-f supabase/migrations/20261231160000_formas_pago_apagadas.sql] -f docs/gastos/escenarios-formas-apagadas.sql -c rollback
create temp table _r (n serial, caso text, ok boolean, detalle text);

insert into auth.users (id, email) values ('00000000-0000-4000-8000-0000000000f1', 'qa-formas-admin@chipacitos.test');
insert into profiles (id, nombre, rol) values ('00000000-0000-4000-8000-0000000000f1', 'QA formas admin', 'admin')
  on conflict (id) do update set nombre = excluded.nombre, rol = excluded.rol, estado = 'activo';
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000f1","role":"authenticated"}', true);

create function pg_temp.caso(p_caso text, p_sql text, p_error text default null) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    insert into _r (caso, ok, detalle) values (p_caso, p_error is not null and sqlerrm like '%' || p_error || '%', sqlerrm);
    return;
  end;
  insert into _r (caso, ok, detalle) values (p_caso, p_error is null, case when p_error is not null then 'no dio error' end);
end $$;
create function pg_temp.ver(p_caso text, p_ok boolean, p_detalle text default null) returns void language sql as $$
  insert into _r (caso, ok, detalle) values (p_caso, coalesce(p_ok, false), p_detalle);
$$;

-- «QA apagada» empieza encendida: así se carga lo que ya la tenía. Después se apaga.
insert into formas_pago (nombre, tipo, activo) values ('QA apagada', 'transferencia', true);
insert into locales_config (sucursal, activo) values ('QA FORMAS', true);
insert into cajas (nombre, tipo, unidad, saldo_inicial, saldo_inicial_fecha) values ('QA banco formas', 'banco', null, 0, '2026-01-01'),
  ('QA caja formas', 'efectivo', 'QA FORMAS', 1000, '2026-01-01'), ('QA caja destino', 'efectivo', 'ADMINISTRACION', 0, '2026-01-01');
update locales_config set tiene_fudo = true, caja_default = 'QA caja formas' where sucursal = 'QA FORMAS';
insert into proveedores (id, nombre) values ('00000000-0000-4000-8000-0000000000f2', 'QA proveedor formas');
insert into clientes (id, nombre) values ('00000000-0000-4000-8000-0000000000f3', 'QA cliente formas');
create function pg_temp.caja(p text) returns uuid language sql as $$ select id from cajas where nombre = p $$;

-- Un gasto con forma, por la misma función que usa la pantalla.
create function pg_temp.gasto(p_forma text, p_id uuid default null, p_obs text default 'QA', p_pago jsonb default null) returns uuid language sql as $$
  select gastos_guardar(p_id => p_id, p_fecha => _hoy_ar(), p_local => 'QA FORMAS', p_cuenta => '5.3.01.02', p_proveedor_id => '00000000-0000-4000-8000-0000000000f2',
    p_monto => 100, p_forma_pago => p_forma, p_observaciones => p_obs, p_comprobante => '{"tipo":"sin_factura"}', p_pago => p_pago) $$;
create function pg_temp.repite(p_forma text, p_id uuid default null, p_monto numeric default 50) returns uuid language sql as $$
  select gastos_recurrente_guardar(p_id => p_id, p_nombre => 'QA repite ' || p_forma, p_local => 'QA FORMAS', p_cuenta => '5.3.01.02', p_proveedor_id => '00000000-0000-4000-8000-0000000000f2',
    p_monto => p_monto, p_forma_pago => p_forma, p_vence_dia => 10, p_desde => date_trunc('month', _hoy_ar())::date) $$;
create function pg_temp.pagar(p_forma text, p_gasto uuid) returns uuid language sql as $$
  select pagos_registrar(jsonb_build_object('fecha', _hoy_ar(), 'forma', p_forma, 'cuenta_id', pg_temp.caja('QA banco formas'), 'importe', 10),
    jsonb_build_array(jsonb_build_object('gasto_id', p_gasto, 'monto', 10))) $$;
create function pg_temp.cobrar(p_forma text) returns uuid language sql as $$
  select cobros_registrar(jsonb_build_object('fecha', _hoy_ar(), 'cliente_id', '00000000-0000-4000-8000-0000000000f3', 'unidad', 'QA FORMAS', 'forma', p_forma,
    'cuenta_id', pg_temp.caja('QA banco formas'), 'importe', 10)) $$;

create temp table _v as select pg_temp.gasto('QA apagada') as g_apagada, pg_temp.gasto('Transferencia') as g_otra, pg_temp.repite('QA apagada') as r_apagada, pg_temp.repite('Transferencia') as r_otra;
select pg_temp.caso('Encendida se usa en todo', format('select pg_temp.pagar(%L, %L), pg_temp.cobrar(%L)', 'QA apagada', (select g_apagada from _v), 'QA apagada'));
update formas_pago set activo = false where nombre = 'QA apagada';

-- Se rechaza al elegirla
select pg_temp.caso('Gasto nuevo', $q$select pg_temp.gasto('QA apagada')$q$, '«QA apagada» está apagada. Elegí otra forma de pago.');
select pg_temp.caso('Gasto nuevo, con espacios', $q$select pg_temp.gasto(' QA apagada ')$q$, 'está apagada');
select pg_temp.caso('Gasto nuevo ya pagado', $q$select pg_temp.gasto('QA apagada', p_pago => jsonb_build_object('fecha_pago', _hoy_ar(), 'caja', 'QA banco formas'))$q$, 'está apagada');
select pg_temp.caso('Cambiar un gasto a la apagada', format('select pg_temp.gasto(%L, %L)', 'QA apagada', (select g_otra from _v)), 'está apagada');
select pg_temp.caso('Gasto que se repite nuevo', $q$select pg_temp.repite('QA apagada')$q$, 'está apagada');
select pg_temp.caso('Cambiar uno que se repite a la apagada', format('select pg_temp.repite(%L, %L)', 'QA apagada', (select r_otra from _v)), 'está apagada');
select pg_temp.caso('Pago', format('select pg_temp.pagar(%L, %L)', 'QA apagada', (select g_otra from _v)), 'está apagada');
select pg_temp.caso('Pago desde el gasto', format('select gastos_registrar_pago(%L, _hoy_ar(), %L, %L, null, 10)', (select g_otra from _v), 'QA apagada', 'QA banco formas'), 'está apagada');
select pg_temp.caso('Cobro', $q$select pg_temp.cobrar('QA apagada')$q$, 'está apagada');
select pg_temp.caso('«Liquidación» no se elige en un pago', format('select pg_temp.pagar(%L, %L)', 'Liquidación', (select g_otra from _v)), 'está apagada');

-- Lo que sigue andando
select pg_temp.caso('Las encendidas siguen', format('select pg_temp.gasto(%L), pg_temp.repite(%L), pg_temp.pagar(%1$L, %3$L), pg_temp.cobrar(%1$L)', 'Transferencia', 'Efectivo', (select g_otra from _v)));
select pg_temp.caso('Editar el gasto que ya la tenía (tiene un pago con ella)', format($q$select gastos_guardar(p_id => %L, p_fecha => _hoy_ar(), p_local => 'QA FORMAS', p_cuenta => '5.3.01.03',
  p_proveedor_id => '00000000-0000-4000-8000-0000000000f2', p_monto => 120, p_forma_pago => 'QA apagada', p_observaciones => 'QA editado', p_comprobante => '{"tipo":"sin_factura"}', p_motivo => 'QA')$q$, (select g_apagada from _v)));
select pg_temp.ver('… guarda el cambio y la forma', (select g.observaciones = 'QA editado' and g.monto = 120 and g.forma_pago = 'QA apagada' from gastos g join _v on g.id = g_apagada));
select pg_temp.caso('Pagar con otra forma el que la tenía', format('select pg_temp.pagar(%L, %L)', 'Transferencia', (select g_apagada from _v)));
select pg_temp.caso('Editar el que se repite sin cambiarla', format('select pg_temp.repite(%L, %L, 77)', 'QA apagada', (select r_apagada from _v)));
select pg_temp.ver('… guarda el cambio', (select monto = 77 and forma_pago = 'QA apagada' from gastos_recurrentes r join _v on r.id = r_apagada));
select pg_temp.caso('Generar los que se repiten', $q$select gastos_generar_recurrentes()$q$);
select pg_temp.ver('… con la forma apagada también', (select count(*) = 1 and bool_and(g.forma_pago = 'QA apagada' and g.monto = 77) from gastos g join _v on g.recurrente_id = r_apagada));

-- Fudo: entra uno nuevo con la forma apagada y se vuelve a sincronizar. Lo hace el sistema.
select set_config('request.jwt.claims', '{"role":"service_role"}', true);
create function pg_temp.fudo(p_monto numeric) returns jsonb language sql as $$
  select gastos_fudo_aplicar('QA FORMAS', jsonb_build_array(jsonb_build_object('fudo_id', 'qa-f1', 'fecha', _hoy_ar(), 'monto', p_monto, 'descripcion', 'QA fudo', 'forma', 'QA apagada',
    'estado', 'Pagado', 'cancelado', false, 'pagos', jsonb_build_array(jsonb_build_object('id', 'qa-p1', 'fecha', _hoy_ar(), 'monto', p_monto, 'forma', 'QA apagada')))), false, 'script') $$;
select pg_temp.caso('Fudo: gasto nuevo con la apagada', 'select pg_temp.fudo(30)');
select pg_temp.ver('… entró pagado', (select forma_pago = 'QA apagada' and estado = 'Pagado' from gastos where fudo_id = 'qa-f1' and local = 'QA FORMAS'));
select pg_temp.caso('Fudo: el mismo, corregido', 'select pg_temp.fudo(35)');
select pg_temp.ver('… tomó el monto', (select monto = 35 and estado = 'Pagado' from gastos where fudo_id = 'qa-f1' and local = 'QA FORMAS'));
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-0000000000f1","role":"authenticated"}', true);
select pg_temp.caso('Clasificar el de Fudo sin tocar la forma', $q$select gastos_guardar(p_id => id, p_fecha => fecha, p_local => local, p_cuenta => '5.3.01.02', p_proveedor_id => proveedor_id, p_monto => monto, p_forma_pago => forma_pago)
  from gastos where fudo_id = 'qa-f1' and local = 'QA FORMAS'$q$);

-- Liquidación semanal y apertura: usan «Liquidación», apagada a propósito
select pg_temp.ver('«Liquidación» está apagada', (select activo is false from formas_pago where nombre = 'Liquidación'));
insert into gastos (fecha, local, cuenta, monto, forma_pago, estado, origen, periodo, comprobante_tipo, sin_proveedor_motivo)
  select date_trunc('week', _hoy_ar())::date, 'QA FORMAS', '5.1.04.01', m, 'Transferencia', 'Pendiente de pago', 'manual', to_char(date_trunc('week', _hoy_ar()), 'YYYY-MM'), 'sin_factura', 'QA' from unnest(array[100, 200]) m;
select pg_temp.caso('Liquidación semanal', $q$select liquidacion_registrar(jsonb_build_object('local', 'QA FORMAS', 'desde', date_trunc('week', _hoy_ar())::date, 'efectivo', 100,
  'efectivo_origen', pg_temp.caja('QA caja formas'), 'efectivo_destino', pg_temp.caja('QA caja destino')))$q$);
select pg_temp.caso('Apertura', $q$select liquidacion_apertura(_hoy_ar(), 'QA')$q$);
select pg_temp.ver('… quedó todo saldado', (select count(*) = 2 and bool_and(estado = 'Pagado') from gastos where local = 'QA FORMAS' and cuenta = '5.1.04.01'));

-- Al encenderla se vuelve a elegir
update formas_pago set activo = true where nombre = 'QA apagada';
select pg_temp.caso('Encendida de nuevo, se elige', $q$select pg_temp.gasto('QA apagada')$q$);

select case when ok then 'OK' else 'FALLA' end as r, n, caso, detalle from _r where not ok
union all select 'TOTAL', count(*)::int, count(*) filter (where ok) || ' bien', count(*) filter (where not ok) || ' mal' from _r;
