-- Escenarios de T13: la sincronización de Fudo saltea los gastos que no cambiaron.
-- Cada escenario corre los mismos pasos con la función de antes (gastos_fudo_aplicar_vieja) y con la
-- nueva, y compara todo lo que queda en la base: gastos, vencimientos, pagos, historial y resúmenes.
-- Se corre con docs/gastos/correr-fudo-solo-cambios.sh, que arma la transacción (se descarta al final)
-- y crea la función de antes a partir de la reversión.
-- Usa un local, cajas y meses (2019) inventados: no toca filas reales, salvo una del plan de cuentas (caso 47).
create temp table _r (n serial, caso text, ok boolean, detalle text);
create temp table _esc (n serial, caso text, saltea int, pasos text[]);

insert into cajas (nombre) values ('ZZ Caja 1'), ('ZZ Caja 2');
insert into locales_config (sucursal, activo, tiene_fudo, caja_default) values ('ZZ LOCAL', false, true, 'ZZ Caja 1');
insert into gastos_fudo_equivalencias (etiqueta, texto, cuenta)
  values (_gastos_fudo_etiqueta('ZZ Categoria', null), 'ZZ Categoria', '5.1.01.01') on conflict do nothing;

-- Un gasto como lo manda la app. p_extra pisa o agrega campos.
create function pg_temp.it(p_id text, p_monto numeric, p_pagos jsonb default '[]', p_extra jsonb default '{}') returns jsonb
language sql as $$
  select jsonb_build_object('fudo_id', p_id, 'fecha', '2019-02-10', 'monto', p_monto, 'descripcion', 'zz ' || p_id,
    'categoria', 'ZZ Categoria', 'proveedor', 'Prov ' || p_id, 'estado', case when p_pagos = '[]' then 'UNPAID' else 'PAID' end,
    'cancelado', false, 'vencimiento', null, 'forma', 'Cta. Cte.', 'pagos', p_pagos) || p_extra
$$;
create function pg_temp.pg(p_id text, p_monto numeric, p_fecha text default '2019-02-11', p_forma text default 'Efectivo') returns jsonb
language sql as $$ select jsonb_build_object('id', p_id, 'fecha', p_fecha, 'monto', p_monto, 'forma', p_forma) $$;
-- La lista de siempre: A impago, B pagado, C con dos pagos parciales, D pagado y con vencimiento.
create function pg_temp.base(p_cambios jsonb default '{}') returns jsonb language sql as $$
  select jsonb_agg(i || coalesce(p_cambios->(i->>'fudo_id'), '{}') order by i->>'fudo_id') from (values
    (pg_temp.it('A', 1000)),
    (pg_temp.it('B', 500, jsonb_build_array(pg_temp.pg('pB', 500)))),
    (pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC1', 300), pg_temp.pg('pC2', 200, '2019-03-02')))),
    (pg_temp.it('D', 700, jsonb_build_array(pg_temp.pg('pD', 700)), '{"vencimiento":"2019-02-28"}'))) x(i)
$$;
create function pg_temp.gid(p text) returns uuid language sql as $$ select id from gastos where local = 'ZZ LOCAL' and fudo_id = p $$;
create function pg_temp.g(p text) returns gastos language sql as $$ select g from gastos g where local = 'ZZ LOCAL' and fudo_id = p $$;
create function pg_temp.pago(p text) returns uuid language sql as $$ select id from pagos where fudo_payment_id = p and anulado_en is null $$;
create function pg_temp.pago_app(p text) returns uuid language sql as $$
  select p2.id from pagos p2 join gastos_pagos a on a.pago_id = p2.id where a.gasto_id = pg_temp.gid(p) and p2.origen = 'app' and p2.anulado_en is null $$;
create function pg_temp.mes(p text, p_estado text) returns void language sql as $$
  insert into periodos (periodo, estado) values (p, p_estado) on conflict (periodo) do update set estado = excluded.estado $$;
create function pg_temp.exigir(p boolean, p_que text) returns void language plpgsql as $$
begin if p is not true then raise exception 'El escenario no se armó: %', p_que; end if; end $$;
create function pg_temp.app() returns void language sql as $$
  select set_config('request.jwt.claim.sub', '37794588-426a-4699-85df-889b6b828e07', true),
         set_config('request.jwt.claims', '{"sub":"37794588-426a-4699-85df-889b6b828e07","role":"authenticated"}', true); $$;
create function pg_temp.cron() returns void language sql as $$
  select set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claims', '{"role":"service_role"}', true); $$;

-- Todo lo que queda en la base, sin ids propios ni las horas de creación y de sincronización.
create function pg_temp.foto(p_desde bigint) returns jsonb language sql as $$
  select jsonb_build_object(
    'gastos', (select jsonb_agg(to_jsonb(g) - 'id' - 'fudo_sincronizado_en' order by g.fudo_id) from gastos g where g.local = 'ZZ LOCAL'),
    'vencimientos', (select jsonb_agg(to_jsonb(v) - 'id' - 'gasto_id' || jsonb_build_object('g', g.fudo_id) order by g.fudo_id, v.nro)
                     from gastos_vencimientos v join gastos g on g.id = v.gasto_id where g.local = 'ZZ LOCAL'),
    'pagos', (select jsonb_agg(f order by f::text) from (
                select to_jsonb(p) - 'id' - 'created_at' || jsonb_build_object('g', g.fudo_id, 'aplicado', to_jsonb(a) - 'id' - 'gasto_id' - 'pago_id' - 'created_at') f
                from gastos_pagos a join pagos p on p.id = a.pago_id join gastos g on g.id = a.gasto_id where g.local = 'ZZ LOCAL') x),
    -- (sin la anotación de lo que espera: desde 20261231140000 no se repite; la cuentan los escenarios de pago corregido)
    'historial', (select jsonb_agg(f order by f::text) from (
                select jsonb_build_object('t', tabla, 'a', accion, 'm', motivo, 'u', usuario, 'antes', antes - 'fudo_espera' - 'id' - 'gasto_id' - 'pago_id',
                                          'despues', despues - 'fudo_espera' - 'id' - 'gasto_id' - 'pago_id') f
                from historial_cambios where id > p_desde and (accion <> 'edicion' or despues - 'fudo_espera' <> '{}')) x),
    'sync', (select jsonb_agg(to_jsonb(s) - 'id' - 'creado_en' order by (to_jsonb(s) - 'id' - 'creado_en')::text) from gastos_fudo_sync s where s.local = 'ZZ LOCAL'))
$$;

-- Corre los pasos con una función y devuelve la foto; lo escrito se descarta. Un paso que empieza con
-- «sync» es una sincronización: «sync <lista>» lee todo y «sync- <lista>» no llega a leer todo.
create function pg_temp.correr(p_pasos text[], p_fn text) returns jsonb language plpgsql as $$
declare v_paso text; v_r jsonb; v_res jsonb := '[]'; v_out jsonb; v_desde bigint; v_quietos int;
begin
  begin
    select coalesce(max(id), 0) into v_desde from historial_cambios;
    perform pg_temp.cron();
    foreach v_paso in array p_pasos loop
      if v_paso like 'sync%' then
        perform set_config('app.sin_historial', 'on', true);
        update gastos set fudo_sincronizado_en = '2000-01-01' where local = 'ZZ LOCAL';
        perform set_config('app.sin_historial', '', true);
        execute format('select %I(%L, (%s), %L, %L)', p_fn, 'ZZ LOCAL', regexp_replace(v_paso, '^sync-? ', ''), v_paso not like 'sync-%', 'script') into v_r;
        v_res := v_res || v_r;
      else
        execute v_paso;
      end if;
    end loop;
    select count(*) into v_quietos from gastos where local = 'ZZ LOCAL' and fudo_sincronizado_en = '2000-01-01';
    v_out := pg_temp.foto(v_desde) || jsonb_build_object('resultados', v_res, 'quietos', v_quietos);
    raise exception using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then null;
    when others then v_out := jsonb_build_object('error', sqlerrm, 'paso', v_paso);
  end;
  return v_out;
end $$;

-- saltea = cuántos gastos tiene que saltear la nueva en la última sincronización (null: no se controla).
insert into _esc (caso, saltea, pasos) values
-- Sin cambios y cambios en Fudo
('primera lectura', 0, array['sync pg_temp.base()']),
('segunda lectura igual: se saltean los 4', 4, array['sync pg_temp.base()', 'sync pg_temp.base()']),
('igual, sin leer todo', 4, array['sync pg_temp.base()', 'sync- pg_temp.base()']),
('igual, lo sincroniza un admin', 4, array['sync pg_temp.base()', 'select pg_temp.app()', 'sync pg_temp.base()']),
('cambia el monto de uno', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"B":{"monto":650}}')$$, $$sync pg_temp.base('{"B":{"monto":650}}')$$, $$sync pg_temp.base('{"B":{"monto":400}}')$$]),
('cambia la fecha en el mes y a otro mes', 2, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"fecha":"2019-02-12"},"B":{"fecha":"2019-03-05"}}')$$]),
('cambia la descripción', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"descripcion":"otra"}}')$$]),
('la descripción se vacía', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"descripcion":null}}')$$]),
('la categoría cambia a una sin equivalencia y vuelve', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"categoria":"ZZ sin cuenta"}}')$$, 'sync pg_temp.base()']),
('cambia el proveedor', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"proveedor":"Otro"}}')$$]),
('cambia el estado de Fudo', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"estado":"PARTIAL"}}')$$]),
('Fudo agrega un vencimiento', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"vencimiento":"2019-03-15"}}')$$]),
('Fudo cambia un vencimiento que ya estaba', 4, array['sync pg_temp.base()', $$sync pg_temp.base('{"D":{"vencimiento":"2019-03-15"}}')$$]),
('entra uno nuevo', 4, array['sync pg_temp.base()', $$sync pg_temp.base() || pg_temp.it('N', 50, jsonb_build_array(pg_temp.pg('pN', 50)))$$]),
-- Pagos de Fudo
('se paga en Fudo', 3, array['sync pg_temp.base()', $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$]),
('se suma un pago', 3, array['sync pg_temp.base()', $$sync pg_temp.base(jsonb_build_object('C', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pC1', 300), pg_temp.pg('pC2', 200, '2019-03-02'), pg_temp.pg('pC3', 400)))))$$]),
('un pago deja de venir', 3, array['sync pg_temp.base()', $$sync pg_temp.base(jsonb_build_object('C', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pC1', 300)))))$$]),
('dejan de venir todos los pagos', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"B":{"pagos":[]}}')$$]),
('cambia la fecha de un pago', 3, array['sync pg_temp.base()', $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 500, '2019-02-20')))))$$]),
('cambia el monto o la forma del mismo pago', null, array['sync pg_temp.base()', $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 450, '2019-02-11', 'Tarjeta')))))$$]),
('un pago reemplazado por otro', 3, array['sync pg_temp.base()', $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pX', 500)))))$$]),
('los pagos vienen en otro orden', 4, array['sync pg_temp.base()', $$sync pg_temp.base(jsonb_build_object('C', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pC2', 200, '2019-03-02'), pg_temp.pg('pC1', 300)))))$$]),
-- Cancelados y los que ya no vienen
('se cancela', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"B":{"cancelado":true}}')$$]),
('cancelado que sigue cancelado', 4, array['sync pg_temp.base()', $$sync pg_temp.base('{"B":{"cancelado":true}}')$$, $$sync pg_temp.base('{"B":{"cancelado":true}}')$$]),
('cancelado que vuelve a la vida', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, 'sync pg_temp.base()']),
('cancelado que nunca entró', 4, array['sync pg_temp.base()', $$sync pg_temp.base() || pg_temp.it('N', 50, '[]', '{"cancelado":true}')$$]),
('deja de venir: se anula, y después vuelve', 3, array['sync pg_temp.base()', $$sync pg_temp.base() - 1$$, 'select pg_temp.exigir((pg_temp.g(''B'')).estado = ''Anulado'', ''B anulado'')', 'sync pg_temp.base()']),
('deja de venir, sin leer todo: no se anula', null, array['sync pg_temp.base()', $$sync- pg_temp.base() - 1$$, 'select pg_temp.exigir((pg_temp.g(''B'')).estado = ''Pagado'', ''B sigue'')']),
('no viene ninguno', null, array['sync pg_temp.base()', $$sync '[]'::jsonb$$]),
-- Cosas hechas en la app
('pago en la app; Fudo sigue igual', 4, array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', 'sync pg_temp.base()']),
('pago en la app; después también en Fudo', null, array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$]),
('se anula el pago de la app: entra el de Fudo', 3, array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$, 'select pg_temp.app()', $$select gastos_anular_pago(pg_temp.pago_app('A'), 'prueba')$$, 'select pg_temp.cron()', $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$]),
('se anula a mano un pago de Fudo: vuelve a entrar', 3, array['sync pg_temp.base()', $$update pagos set anulado_en = now(), anulado_motivo = 'zz' where id = pg_temp.pago('pB')$$, 'sync pg_temp.base()']),
('pagado en la app y Fudo baja el monto: a revisar, y se repite', null, array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', $$sync pg_temp.base('{"A":{"monto":600}}')$$, $$select pg_temp.exigir((pg_temp.g('A')).fudo_revisar, 'A a revisar')$$, $$sync pg_temp.base('{"A":{"monto":600}}')$$]),
('a revisar y se anula el pago de la app: deja de estarlo', 3, array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', $$sync pg_temp.base('{"A":{"monto":600}}')$$, 'select pg_temp.app()', $$select gastos_anular_pago(pg_temp.pago_app('A'), 'prueba')$$, 'select pg_temp.cron()', $$sync pg_temp.base('{"A":{"monto":600}}')$$]),
('pagado en la app y se cancela en Fudo; después se anula el pago', 3, array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, 'select pg_temp.app()', $$select gastos_anular_pago(pg_temp.pago_app('A'), 'prueba')$$, 'select pg_temp.cron()', $$sync pg_temp.base('{"A":{"cancelado":true}}')$$]),
('pagado en la app y deja de venir', null, array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', 'sync pg_temp.base() - 0', 'sync pg_temp.base() - 0', 'sync pg_temp.base()']),
('se cambió el monto en la app: Fudo lo repone', 3, array['sync pg_temp.base()', $$update gastos set monto = 999 where id = pg_temp.gid('A')$$, 'sync pg_temp.base()']),
('se cambió la fecha en la app', 3, array['sync pg_temp.base()', $$update gastos set fecha = '2019-02-25' where id = pg_temp.gid('A')$$, 'sync pg_temp.base()']),
('se cambió el período en la app', null, array['sync pg_temp.base()', $$update gastos set periodo = '2019-03' where id = pg_temp.gid('A')$$, $$update gastos set periodo = '2019-03', fecha = '2019-03-01' where id = pg_temp.gid('B')$$, 'sync pg_temp.base()', 'sync pg_temp.base()']),
('se cargó un vencimiento en la app; y se borró uno de Fudo', 3, array['sync pg_temp.base()', $$update gastos set fecha_vencimiento = '2019-04-01' where id = pg_temp.gid('A')$$, $$update gastos set fecha_vencimiento = null where id = pg_temp.gid('D')$$, 'sync pg_temp.base()']),
('el vencimiento único no coincide', 3, array['sync pg_temp.base()', $$update gastos_vencimientos set fecha = '2019-05-01', importe = 1 where gasto_id = pg_temp.gid('A')$$, 'sync pg_temp.base()']),
('el vencimiento único tiene otro importe', 3, array['sync pg_temp.base()', $$update gastos_vencimientos set importe = 1 where gasto_id = pg_temp.gid('A')$$, 'sync pg_temp.base()']),
('el vencimiento único tiene otra fecha', 3, array['sync pg_temp.base()', $$update gastos_vencimientos set fecha = '2019-05-01' where gasto_id = pg_temp.gid('D')$$, 'sync pg_temp.base()']),
('pagado de más en la app y sin la marca de revisar: se marca', 3, array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', $$sync pg_temp.base('{"A":{"monto":600}}')$$, $$update gastos set fudo_revisar = false where id = pg_temp.gid('A')$$, $$sync pg_temp.base('{"A":{"monto":600}}')$$]),
('sin cuenta pero marcado como automático', 3, array['sync pg_temp.base()', $$update gastos set cuenta = null where id = pg_temp.gid('A')$$, $$update gastos set cuenta_automatica = true where id = pg_temp.gid('A')$$, 'sync pg_temp.base()']),
('dos vencimientos en la app: no se tocan', 4, array['sync pg_temp.base()', $$update gastos_vencimientos set importe = 400 where gasto_id = pg_temp.gid('A')$$, $$insert into gastos_vencimientos (gasto_id, nro, fecha, importe) values (pg_temp.gid('A'), 2, '2019-05-01', 600)$$, 'sync pg_temp.base()']),
('quedó anulado sin que Fudo lo cancele', 3, array['sync pg_temp.base()', $$update gastos set estado = 'Anulado', anulado_en = now(), anulado_motivo = 'zz' where id = pg_temp.gid('A')$$, 'sync pg_temp.base()']),
('el estado quedó mal', 3, array['sync pg_temp.base()', $$update gastos set estado = 'Pagado' where id = pg_temp.gid('C')$$, 'sync pg_temp.base()']),
('marcado para revisar la cuenta, sincroniza un admin', 3, array['sync pg_temp.base()', $$update gastos set revisar_cuenta = true where id = pg_temp.gid('A')$$, 'select pg_temp.app()', 'sync pg_temp.base()']),
-- Configuración
('cambia el plan de cuentas', null, array['sync pg_temp.base()', $$update plan_cuentas set rubro_gasto = 'ZZ rubro' where codigo = '5.1.01.01'$$, 'sync pg_temp.base()']),
('clasificado a mano', 4, array['sync pg_temp.base()', $$update gastos set cuenta = (select min(codigo) from plan_cuentas where codigo <> '5.1.01.01' and _gastos_cuenta_valida(codigo)) where id = pg_temp.gid('A')$$, 'sync pg_temp.base()']),
('cambia la caja del local: los pagos viejos quedan, el nuevo va a la otra', 3, array['sync pg_temp.base()', $$update locales_config set caja_default = 'ZZ Caja 2' where sucursal = 'ZZ LOCAL'$$, $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$]),
('cambia la caja del local, sin nada nuevo', 4, array['sync pg_temp.base()', $$update locales_config set caja_default = 'ZZ Caja 2' where sucursal = 'ZZ LOCAL'$$, 'sync pg_temp.base()']),
('el local queda sin caja', 3, array['sync pg_temp.base()', $$update locales_config set caja_default = null where sucursal = 'ZZ LOCAL'$$, $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$]),
('un pago de Fudo se pasó a otra cuenta en la app', 4, array['sync pg_temp.base()', $$update pagos set cuenta_id = _cuenta_por_nombre('ZZ Caja 2') where id = pg_temp.pago('pB')$$, 'sync pg_temp.base()']),
('cambia la equivalencia de la categoría', 4, array['sync pg_temp.base()', $$delete from gastos_fudo_equivalencias where etiqueta = _gastos_fudo_etiqueta('ZZ Categoria', null)$$, 'sync pg_temp.base()']),
-- Mes cerrado
('se cierra el mes y todo sigue igual', 4, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.base()', 'sync pg_temp.base()']),
('mes cerrado y cambia el plan de cuentas', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$update plan_cuentas set rubro_gasto = 'ZZ rubro' where codigo = '5.1.01.01'$$, 'sync pg_temp.base()']),
('mes cerrado: el cambio queda en espera, se repite y entra al reabrir', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base('{"A":{"monto":1200}}')$$, $$select pg_temp.exigir((pg_temp.g('A')).fudo_espera is not null, 'A en espera')$$, $$sync pg_temp.base('{"A":{"monto":1200}}')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.base('{"A":{"monto":1200}}')$$]),
('mes cerrado: el cambio se deshace en Fudo', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base('{"A":{"monto":1200}}')$$, 'sync pg_temp.base()', 'sync pg_temp.base()']),
('mes cerrado: entra uno nuevo en espera, y al reabrir sale solo', 4, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base() || pg_temp.it('N', 50, jsonb_build_array(pg_temp.pg('pN', 50)))$$, $$select pg_temp.exigir((pg_temp.g('N')).en_espera, 'N en espera')$$, $$sync pg_temp.base() || pg_temp.it('N', 50, jsonb_build_array(pg_temp.pg('pN', 50)))$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.base() || pg_temp.it('N', 50, jsonb_build_array(pg_temp.pg('pN', 50)))$$]),
('en espera y se cancela, y después revive', null, array[$$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.base()', $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, 'sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'abierto')$$, 'sync pg_temp.base()']),
('en espera y se elige otro mes en la app', null, array[$$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_espera_resolver(pg_temp.gid('A'), '2019-04')$$, $$select gastos_espera_resolver(pg_temp.gid('B'), '2019-04')$$, 'select pg_temp.cron()', 'sync pg_temp.base()', 'sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'abierto')$$, 'sync pg_temp.base()']),
('mes cerrado: pago nuevo con fecha de un mes abierto entra igual', 3, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000, '2019-03-04')))))$$]),
('mes cerrado: pago con fecha del mes cerrado queda pendiente y entra al reabrir', 3, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$, $$select pg_temp.exigir((pg_temp.g('A')).fudo_espera is not null, 'pago pendiente')$$, $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.base(jsonb_build_object('A', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pA', 1000)))))$$]),
('mes cerrado: un pago del mes cerrado deja de venir', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base('{"B":{"pagos":[]}}')$$, $$sync pg_temp.base('{"B":{"pagos":[]}}')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.base('{"B":{"pagos":[]}}')$$]),
('mes cerrado: cambia la fecha de un pago', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 500, '2019-03-20')))))$$, $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 500, '2019-03-20')))))$$]),
('pago de un mes cerrado para un gasto del mes siguiente', null, array[$$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 500, '2019-01-30')))))$$, $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 500, '2019-01-30')))))$$, $$select pg_temp.mes('2019-01', 'abierto')$$, $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 500, '2019-01-30')))))$$]),
('mes cerrado: deja de venir, se repite y se anula al reabrir', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.base() - 0', $$select pg_temp.exigir((pg_temp.g('A')).fudo_espera is not null, 'A pendiente')$$, 'sync pg_temp.base() - 0', $$select pg_temp.mes('2019-02', 'abierto')$$, 'sync pg_temp.base() - 0']),
('mes cerrado: se cancela y al reabrir se anula', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.base('{"A":{"cancelado":true}}')$$]),
('mes cerrado: un cancelado de antes revive', null, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base('{"A":{"cancelado":true}}')$$, 'sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'abierto')$$, 'sync pg_temp.base()']),
('mes cerrado: Fudo agrega un vencimiento', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base('{"A":{"vencimiento":"2019-03-15"}}')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.base('{"A":{"vencimiento":"2019-03-15"}}')$$]),
('mes cerrado: cambia la fecha a un mes abierto', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base('{"A":{"fecha":"2019-03-05"}}')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.base('{"A":{"fecha":"2019-03-05"}}')$$]),
('un mes abierto pasa a uno cerrado', null, array['sync pg_temp.base()', $$select pg_temp.mes('2019-03', 'cerrado')$$, $$sync pg_temp.base('{"A":{"fecha":"2019-03-05"}}')$$]),
-- Datos raros en la lista
('el mismo gasto dos veces, primero cambiado', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"monto":1500}}') || pg_temp.it('A', 1000)$$]),
('el mismo gasto dos veces, después cambiado', 3, array['sync pg_temp.base()', $$sync pg_temp.base() || pg_temp.it('A', 1500)$$]),
('monto en cero, sin fecha, sin id', null, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"monto":0},"B":{"fecha":null}}') || pg_temp.it('', 5) || jsonb_build_array(pg_temp.it('Z', 5) - 'fudo_id')$$]),
('monto con más de dos decimales', null, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"monto":1000.001}}')$$]),
('espacios de más en los textos', 4, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"descripcion":"  zz A "}}')$$]),
('pagos sin id o en cero', null, array['sync pg_temp.base()', $$sync pg_temp.base('{"B":{"pagos":[{"id":"pB","fecha":"2019-02-11","monto":500},{"id":"","monto":9},{"id":"q","monto":0}]}}')$$]),
('un pago que ya estaba pasa a monto cero', 3, array['sync pg_temp.base()', $$sync pg_temp.base('{"B":{"pagos":[{"id":"pB","fecha":"2019-02-11","monto":0}]}}')$$]),
('un pago sin id de Fudo y otro que viene sin fecha', null, array['sync pg_temp.base()', $$update pagos set fudo_payment_id = null where id = pg_temp.pago('pB')$$, $$sync pg_temp.base('{"B":{"pagos":[{"id":"pB","monto":500}]}}')$$]),
('el monto viene como texto', null, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"monto":"1000"},"B":{"pagos":[{"id":"pB","fecha":"2019-02-11","monto":"500"}]}}')$$]),
('sin la clave cancelado', null, array['sync pg_temp.base()', $$sync (select jsonb_agg(i - 'cancelado') from jsonb_array_elements(pg_temp.base()) i)$$]),
('nota de crédito', null, array['sync pg_temp.base()', $$update gastos set comprobante_tipo = 'NC' where id = pg_temp.gid('A')$$, 'sync pg_temp.base()', 'sync pg_temp.base()']),
('da error: pagos en null', null, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"pagos":null}}')$$]),
('da error: una fecha imposible', null, array['sync pg_temp.base()', $$sync pg_temp.base('{"A":{"fecha":"2019-02-31"}}')$$]),
('sin la clave pagos', null, array['sync pg_temp.base()', $$sync (select jsonb_agg(i - 'pagos') from jsonb_array_elements(pg_temp.base()) i)$$]),
('pago sin fecha', null, array['sync pg_temp.base()', $$sync pg_temp.base('{"B":{"pagos":[{"id":"pB","monto":500}]}}')$$, $$sync pg_temp.base('{"B":{"pagos":[{"id":"pB","monto":500}]}}')$$]),
('el mismo pago dos veces con fechas distintas', null, array['sync pg_temp.base()', $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 500), pg_temp.pg('pB', 500, '2019-02-20')))))$$, $$sync pg_temp.base(jsonb_build_object('B', jsonb_build_object('pagos', jsonb_build_array(pg_temp.pg('pB', 500), pg_temp.pg('pB', 500, '2019-02-20')))))$$]);

do $$
declare e record; v jsonb; n jsonb; v_salteados int; v_dif text;
begin
  for e in select * from _esc order by n loop
    v := pg_temp.correr(e.pasos, 'gastos_fudo_aplicar_vieja');
    n := pg_temp.correr(e.pasos, 'gastos_fudo_aplicar');
    v_salteados := (n->>'quietos')::int - (v->>'quietos')::int;
    select string_agg(k, ', ') into v_dif from jsonb_object_keys(v || n) k where k <> 'quietos' and v->k is distinct from n->k;
    -- Un error igual en las dos es un escenario mal armado, salvo en los que tienen que dar error.
    insert into _r (caso, ok, detalle) values (e.n || ' ' || e.caso,
      (v ? 'error') = (e.caso like 'da error:%') and v_dif is null and (e.saltea is null or v_salteados = e.saltea),
      'salteados ' || coalesce(v_salteados::text, '-') || coalesce('/' || e.saltea, '') || coalesce(' · distinto: ' || v_dif, '')
      || coalesce(' · vieja: ' || (v->>'error') || ' en ' || (v->>'paso'), '') || coalesce(' · nueva: ' || (n->>'error'), ''));
  end loop;
end $$;

select n, case when ok then 'OK' else 'FALLA' end as r, caso, detalle from _r order by n;
rollback;
