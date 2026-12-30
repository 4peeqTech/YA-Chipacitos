-- Escenarios: en Fudo corrigen el importe de un pago que ya se trajo.
-- Se corre con docs/gastos/correr-fudo-pago-corregido.sh, que arma la transacción (se descarta al final).
-- Usa un local, cajas y meses (2019) inventados: no toca filas reales.
create temp table _r (n serial, caso text, ok boolean, detalle text);
create temp table _esc (n serial, caso text, gasto text, pasos text[], espera jsonb);

-- Con saldo inicial: sin él, una caja no muestra movimientos.
insert into cajas (nombre, saldo_inicial, saldo_inicial_fecha) values ('ZZ Caja 1', 0, '2019-01-01'), ('ZZ Caja 2', 0, '2019-01-01');
insert into locales_config (sucursal, activo, tiene_fudo, caja_default) values ('ZZ LOCAL', false, true, 'ZZ Caja 1');

create function pg_temp.pg(p_id text, p_monto numeric, p_fecha text default '2019-02-11', p_forma text default 'Efectivo') returns jsonb
language sql as $$ select jsonb_build_object('id', p_id, 'fecha', p_fecha, 'monto', p_monto, 'forma', p_forma) $$;
create function pg_temp.it(p_id text, p_monto numeric, p_pagos jsonb, p_fecha text default '2019-02-10') returns jsonb
language sql as $$
  select jsonb_build_object('fudo_id', p_id, 'fecha', p_fecha, 'monto', p_monto, 'descripcion', 'zz ' || p_id,
    'categoria', 'ZZ Categoria', 'proveedor', 'Prov ' || p_id, 'estado', case when p_pagos = '[]' then 'UNPAID' else 'PAID' end,
    'cancelado', false, 'vencimiento', null, 'forma', 'Cta. Cte.', 'pagos', p_pagos) $$;
-- A impago, B pagado, C con dos pagos parciales. p_b y p_c reemplazan a B y a C.
create function pg_temp.base(p_b jsonb default null, p_c jsonb default null, p_a jsonb default null) returns jsonb language sql as $$
  select jsonb_build_array(
    coalesce(p_a, pg_temp.it('A', 1000, '[]')),
    coalesce(p_b, pg_temp.it('B', 500, jsonb_build_array(pg_temp.pg('pB', 500)))),
    coalesce(p_c, pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC1', 300), pg_temp.pg('pC2', 200, '2019-03-02'))))) $$;
-- B con otro gasto, otro pago u otra fecha de pago.
create function pg_temp.b(p_gasto numeric, p_pago numeric, p_fecha text default '2019-02-11', p_id text default 'pB', p_forma text default 'Efectivo') returns jsonb
language sql as $$ select pg_temp.base(pg_temp.it('B', p_gasto, jsonb_build_array(pg_temp.pg(p_id, p_pago, p_fecha, p_forma)))) $$;
create function pg_temp.c(p_uno numeric, p_dos numeric) returns jsonb
language sql as $$ select pg_temp.base(null, pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC1', p_uno), pg_temp.pg('pC2', p_dos, '2019-03-02')))) $$;
create function pg_temp.a(p_pago numeric) returns jsonb
language sql as $$ select pg_temp.base(null, null, pg_temp.it('A', 1000, jsonb_build_array(pg_temp.pg('pA', p_pago)))) $$;
create function pg_temp.gid(p text) returns uuid language sql as $$ select id from gastos where local = 'ZZ LOCAL' and fudo_id = p $$;
create function pg_temp.mes(p text, p_estado text) returns void language sql as $$
  insert into periodos (periodo, estado) values (p, p_estado) on conflict (periodo) do update set estado = excluded.estado $$;
create function pg_temp.app() returns void language sql as $$
  select set_config('request.jwt.claim.sub', '37794588-426a-4699-85df-889b6b828e07', true),
         set_config('request.jwt.claims', '{"sub":"37794588-426a-4699-85df-889b6b828e07","role":"authenticated"}', true); $$;
create function pg_temp.cron() returns void language sql as $$
  select set_config('request.jwt.claim.sub', '', true), set_config('request.jwt.claims', '{"role":"service_role"}', true); $$;

-- Los meses cerrados que nombra el aviso, y los cambios en espera que cuenta «Cerrar mes» en cada mes de 2019.
-- (con «--previa» y «--antes» la función del aviso todavía no existe: da null)
create function pg_temp.meses(p_id uuid) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  if to_regprocedure('public.gastos_espera_meses(uuid)') is not null then
    execute 'select to_jsonb(gastos_espera_meses($1))' into v using p_id;
  end if;
  return v;
end $$;
create function pg_temp.conteo() returns jsonb language sql as $$
  select coalesce(jsonb_object_agg(periodo, cambios_fudo), '{}') from periodos_listar() where periodo like '2019-%' and cambios_fudo > 0 $$;

-- Cómo quedó un gasto, con lo que se ve en la deuda y en la caja.
create function pg_temp.foto(p text, p_desde bigint) returns jsonb language sql as $$
  select jsonb_build_object('monto', g.monto, 'estado', g.estado, 'revisar', g.fudo_revisar, 'espera', g.fudo_espera is not null,
    'saldo', (select v.saldo from v_gastos_todos v where v.id = g.id),
    'caja', (select coalesce(sum(m.importe), 0) from v_cuentas_movimientos m join gastos_pagos a on a.pago_id = m.documento_id where a.gasto_id = g.id),
    'pagos', (select coalesce(jsonb_agg(jsonb_build_array(p.importe, a.monto, p.fecha) order by p.fudo_payment_id, p.fecha), '[]')
              from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = g.id and p.anulado_en is null),
    'anulados', (select count(*) from gastos_pagos a join pagos p on p.id = a.pago_id where a.gasto_id = g.id and p.anulado_en is not null),
    -- cuántas veces se anotó en el historial que algo quedó en espera o dejó de esperar
    'esperas', (select count(*) from historial_cambios h where h.id > p_desde and h.tabla = 'gastos' and h.registro_id::text = g.id::text and h.accion <> 'alta' and h.despues ? 'fudo_espera'),
    'historial', (select coalesce(jsonb_agg(jsonb_build_array(h.tabla, h.antes, h.despues) order by h.id), '[]') from historial_cambios h
                  where h.id > p_desde and h.accion = 'edicion' and (h.antes ? 'importe' or h.antes ? 'monto')
                    and h.registro_id::text in (select x::text from gastos_pagos a, unnest(array[a.id, a.pago_id]) x where a.gasto_id = g.id)))
  from gastos g where g.local = 'ZZ LOCAL' and g.fudo_id = p $$;

-- Corre los pasos y devuelve la foto; lo escrito se descarta. «sync <lista>» es una sincronización.
-- «salteados» son los gastos que la última corrida no repasó.
create function pg_temp.correr(p_gasto text, p_pasos text[], p_conteo boolean) returns jsonb language plpgsql as $$
declare v_paso text; v_out jsonb; v_desde bigint; v_salteados int;
begin
  begin
    select coalesce(max(id), 0) into v_desde from historial_cambios;
    perform pg_temp.cron();
    foreach v_paso in array p_pasos loop
      if v_paso like 'sync%' then
        perform set_config('app.sin_historial', 'on', true);
        update gastos set fudo_sincronizado_en = '2000-01-01' where local = 'ZZ LOCAL';
        perform set_config('app.sin_historial', '', true);
        execute format('select gastos_fudo_aplicar(%L, (%s), true, %L)', 'ZZ LOCAL', substr(v_paso, 6), 'script');
      else
        execute v_paso;
      end if;
    end loop;
    select count(*) into v_salteados from gastos where local = 'ZZ LOCAL' and fudo_sincronizado_en = '2000-01-01';
    perform pg_temp.app(); -- las vistas de deuda y caja piden un usuario
    v_out := pg_temp.foto(p_gasto, v_desde) || jsonb_build_object('salteados', v_salteados, 'meses', pg_temp.meses(pg_temp.gid(p_gasto)));
    if p_conteo then v_out := v_out || jsonb_build_object('conteo', pg_temp.conteo()); end if;
    raise exception using errcode = 'ZZ999';
  exception when sqlstate 'ZZ999' then null;
    when others then v_out := jsonb_build_object('error', sqlerrm, 'paso', v_paso);
  end;
  return v_out;
end $$;

insert into _esc (caso, gasto, pasos, espera) values
-- Mes abierto
('baja solo el importe del pago', 'B', array['sync pg_temp.base()', 'sync pg_temp.b(500, 450)'],
  '{"monto":500,"estado":"Parcial","saldo":50,"caja":-450,"pagos":[[450,450,"2019-02-11"]],"anulados":0,"espera":false,"salteados":2}'),
('suben el gasto y el pago', 'B', array['sync pg_temp.base()', 'sync pg_temp.b(650, 650)'],
  '{"monto":650,"estado":"Pagado","saldo":0,"caja":-650,"pagos":[[650,650,"2019-02-11"]],"anulados":0,"salteados":2}'),
('bajan el gasto y el pago', 'B', array['sync pg_temp.base()', 'sync pg_temp.b(400, 400)'],
  '{"monto":400,"estado":"Pagado","saldo":0,"caja":-400,"pagos":[[400,400,"2019-02-11"]],"revisar":false}'),
-- (entra con la forma «Fudo», que no mueve la caja)
('pagado sin detalle: sube el pago que arma el sistema', 'B', array[$$sync pg_temp.b(500, 500, '2019-02-11', 'gasto-B', 'Fudo')$$, $$sync pg_temp.b(600, 600, '2019-02-11', 'gasto-B', 'Fudo')$$],
  '{"monto":600,"estado":"Pagado","saldo":0,"caja":0,"pagos":[[600,600,"2019-02-11"]],"anulados":0}'),
('de dos pagos corrigen uno y completa el gasto', 'C', array['sync pg_temp.base()', 'sync pg_temp.c(700, 200)'],
  '{"estado":"Pagado","saldo":0,"caja":-900,"pagos":[[700,700,"2019-02-11"],[200,200,"2019-03-02"]],"salteados":2}'),
('importe y fecha a la vez', 'B', array['sync pg_temp.base()', $$sync pg_temp.b(500, 450, '2019-02-20')$$],
  '{"estado":"Parcial","caja":-450,"pagos":[[450,450,"2019-02-20"]],"anulados":0}'),
('importe con centavos', 'B', array['sync pg_temp.base()', 'sync pg_temp.b(500, 450.55)', 'sync pg_temp.b(500, 450.55)'],
  '{"saldo":49.45,"pagos":[[450.55,450.55,"2019-02-11"]],"salteados":3}'),
('la corrida siguiente ya no lo repasa, y el historial guarda un solo cambio', 'B', array['sync pg_temp.base()', 'sync pg_temp.b(500, 450)', 'sync pg_temp.b(500, 450)'],
  '{"salteados":3,"historial":[["pagos",{"importe":500},{"importe":450}],["gastos_pagos",{"monto":500},{"monto":450}]]}'),
('lo corrigen y lo vuelven atrás', 'B', array['sync pg_temp.base()', 'sync pg_temp.b(500, 450)', 'sync pg_temp.base()'],
  '{"estado":"Pagado","saldo":0,"pagos":[[500,500,"2019-02-11"]],"historial":[["pagos",{"importe":500},{"importe":450}],["gastos_pagos",{"monto":500},{"monto":450}],["pagos",{"importe":450},{"importe":500}],["gastos_pagos",{"monto":450},{"monto":500}]]}'),
('un pago anulado a mano y vuelto a traer: se corrige solo el vigente', 'B', array['sync pg_temp.base()', $$update pagos set anulado_en = now(), anulado_motivo = 'zz' where fudo_payment_id = 'pB'$$, 'sync pg_temp.base()', 'sync pg_temp.b(500, 450)'],
  '{"pagos":[[450,450,"2019-02-11"]],"anulados":1,"historial":[["pagos",{"importe":500},{"importe":450}],["gastos_pagos",{"monto":500},{"monto":450}]]}'),
('el pago se había pasado a otra cuenta: se corrige ahí', 'B', array['sync pg_temp.base()', $$update pagos set cuenta_id = _cuenta_por_nombre('ZZ Caja 2') where fudo_payment_id = 'pB'$$, 'sync pg_temp.b(500, 450)', $$do $x$ begin if not exists (select 1 from pagos p join cajas c on c.id = p.cuenta_id where p.fudo_payment_id = 'pB' and c.nombre = 'ZZ Caja 2') then raise exception 'cambió de cuenta'; end if; end $x$ $$],
  '{"caja":-450,"pagos":[[450,450,"2019-02-11"]]}'),
-- Mes cerrado
('mes cerrado: no se toca y queda en espera, también si se repite', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.b(500, 450)', 'sync pg_temp.b(500, 450)'],
  '{"estado":"Pagado","saldo":0,"caja":-500,"pagos":[[500,500,"2019-02-11"]],"espera":true,"historial":[]}'),
('mes cerrado: al reabrir se corrige y deja de esperar', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.b(500, 450)', $$select pg_temp.mes('2019-02', 'abierto')$$, 'sync pg_temp.b(500, 450)'],
  '{"estado":"Parcial","saldo":50,"caja":-450,"pagos":[[450,450,"2019-02-11"]],"espera":false}'),
('mes cerrado: en Fudo lo vuelven atrás y deja de esperar', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.b(500, 450)', $$do $x$ begin if not exists (select 1 from gastos where id = pg_temp.gid('B') and fudo_espera is not null) then raise exception 'no quedó en espera'; end if; end $x$ $$, 'sync pg_temp.base()'],
  '{"estado":"Pagado","pagos":[[500,500,"2019-02-11"]],"espera":false,"historial":[]}'),
('gasto de un mes cerrado pagado en uno abierto: se corrige', 'C', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.c(300, 250)'],
  '{"estado":"Parcial","saldo":350,"pagos":[[300,300,"2019-02-11"],[250,250,"2019-03-02"]],"espera":false}'),
('gasto de un mes abierto con el pago en uno cerrado: queda en espera', 'B', array[$$sync pg_temp.base(pg_temp.it('B', 500, jsonb_build_array(pg_temp.pg('pB', 500, '2019-01-30'))))$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.base(pg_temp.it('B', 500, jsonb_build_array(pg_temp.pg('pB', 450, '2019-01-30'))))$$],
  '{"estado":"Pagado","pagos":[[500,500,"2019-01-30"]],"espera":true}'),
('importe y fecha a un mes cerrado: el importe entra y la fecha espera', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(500, 450, '2019-02-20')$$],
  '{"estado":"Parcial","pagos":[[450,450,"2019-03-05"]],"espera":true}'),
-- Controles: hoy ya andan así y tienen que seguir igual
('control: sin cambios se saltean los 3', 'B', array['sync pg_temp.base()', 'sync pg_temp.base()'], '{"salteados":3,"historial":[],"pagos":[[500,500,"2019-02-11"]]}'),
('control: cambia solo la forma de pago, se saltea', 'B', array['sync pg_temp.base()', $$sync pg_temp.b(500, 500, '2019-02-11', 'pB', 'Tarjeta')$$], '{"salteados":3,"historial":[]}'),
('control: cambia solo la fecha del pago', 'B', array['sync pg_temp.base()', $$sync pg_temp.b(500, 500, '2019-02-20')$$], '{"estado":"Pagado","pagos":[[500,500,"2019-02-20"]],"anulados":0,"historial":[]}'),
('control: borran el pago y cargan otro', 'B', array['sync pg_temp.base()', $$sync pg_temp.b(500, 450, '2019-02-11', 'pX')$$], '{"estado":"Parcial","pagos":[[450,450,"2019-02-11"]],"anulados":1,"historial":[]}'),
('control: pagado en la app, Fudo no toca el pago', 'A', array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('A'), '2019-02-15', 'Efectivo', 'ZZ Caja 1')$$, 'select pg_temp.cron()', 'sync pg_temp.a(1000)', 'sync pg_temp.a(800)'],
  '{"estado":"Pagado","pagos":[[1000,1000,"2019-02-15"]],"revisar":false,"espera":false,"historial":[]}'),
('control: con un pago de Fudo y otro de la app, no se corrige', 'C', array['sync pg_temp.base()', 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('C'), '2019-02-15', 'Efectivo', 'ZZ Caja 1', null, 400)$$, 'select pg_temp.cron()', 'sync pg_temp.c(350, 200)'],
  '{"estado":"Pagado","saldo":0,"espera":false,"historial":[]}');

-- Gasto de un mes cerrado pagado en uno abierto, y en Fudo cambian los dos: el pago espera con el gasto
insert into _esc (caso, gasto, pasos, espera) values
('gasto cerrado, pago abierto: bajan los dos', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-05')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-03-05"]],"historial":[],"meses":["2019-02"]}'),
('gasto cerrado, pago abierto: bajan los dos y se reabre', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.b(400, 400, '2019-03-05')$$],
  '{"monto":400,"estado":"Pagado","saldo":0,"caja":-400,"espera":false,"pagos":[[400,400,"2019-03-05"]],"meses":[]}'),
('gasto cerrado, pago abierto: suben los dos', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(600, 600, '2019-03-05')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-03-05"]],"historial":[]}'),
('gasto cerrado, pago abierto: lo vuelven atrás y deja de esperar', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-05')$$, $$sync pg_temp.b(500, 500, '2019-03-05')$$, $$sync pg_temp.b(500, 500, '2019-03-05')$$],
  '{"monto":500,"estado":"Pagado","espera":false,"pagos":[[500,500,"2019-03-05"]],"historial":[],"salteados":3}'),
('gasto cerrado: el pago que arma el sistema también espera', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05', 'gasto-B', 'Fudo')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-05', 'gasto-B', 'Fudo')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"espera":true,"pagos":[[500,500,"2019-03-05"]]}'),
('gasto cerrado: borran el pago y cargan otro', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-06', 'pX')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-03-05"]],"anulados":0}'),
('gasto cerrado: borran el pago, cargan otro y se reabre', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-06', 'pX')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.b(400, 400, '2019-03-06', 'pX')$$],
  '{"monto":400,"estado":"Pagado","saldo":0,"caja":-400,"espera":false,"pagos":[[400,400,"2019-03-06"]],"anulados":1}'),
('gasto cerrado con dos pagos: corrigen uno y suman otro, esperan todos', 'C', array[$$sync pg_temp.base()$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base(null, pg_temp.it('C', 800, jsonb_build_array(pg_temp.pg('pC1', 300), pg_temp.pg('pC2', 100, '2019-03-02'), pg_temp.pg('pC3', 400, '2019-03-09'))))$$],
  '{"monto":900,"estado":"Parcial","saldo":400,"espera":true,"pagos":[[300,300,"2019-02-11"],[200,200,"2019-03-02"]]}'),
('control: gasto cerrado que cambia y un pago nuevo en un mes abierto: el pago entra', 'A', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base(null, null, pg_temp.it('A', 800, jsonb_build_array(pg_temp.pg('pA', 800, '2019-03-05'))))$$],
  '{"monto":1000,"estado":"Parcial","saldo":200,"caja":-800,"espera":true,"pagos":[[800,800,"2019-03-05"]]}'),
-- Al revés: gasto de un mes abierto (febrero) con el pago en uno cerrado (enero). El monto espera con el pago
('gasto abierto, pago cerrado: bajan los dos', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-01-30"]],"historial":[],"meses":["2019-01"]}'),
('gasto abierto, pago cerrado: suben los dos', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(600, 600, '2019-01-30')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-01-30"]]}'),
('gasto abierto, pago cerrado: bajan los dos y se reabre', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'abierto')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$],
  '{"monto":400,"estado":"Pagado","saldo":0,"caja":-400,"espera":false,"pagos":[[400,400,"2019-01-30"]],"meses":[]}'),
('gasto abierto, pago cerrado: lo vuelven atrás y deja de esperar', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$sync pg_temp.b(500, 500, '2019-01-30')$$, $$sync pg_temp.b(500, 500, '2019-01-30')$$],
  '{"monto":500,"estado":"Pagado","espera":false,"pagos":[[500,500,"2019-01-30"]],"historial":[],"salteados":3}'),
('gasto abierto, pago cerrado: borran el pago y cargan otro', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-01-31', 'pX')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-01-30"]],"anulados":0}'),
('gasto abierto, pago cerrado: lo demás del gasto se actualiza, y al repetirse no cuenta como cambio', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.base(pg_temp.it('B', 400, jsonb_build_array(pg_temp.pg('pB', 400, '2019-01-30'))) || '{"descripcion":"otra"}')$$, $$sync pg_temp.base(pg_temp.it('B', 400, jsonb_build_array(pg_temp.pg('pB', 400, '2019-01-30'))) || '{"descripcion":"otra"}')$$, $$do $x$ begin if (select fudo_descripcion from gastos where id = pg_temp.gid('B')) <> 'otra' or (select sum((resumen->>'cambiados')::int) from gastos_fudo_sync where local = 'ZZ LOCAL') <> 1 then raise exception 'descripción o cuenta de cambios'; end if; end $x$ $$],
  '{"monto":500,"espera":true}'),
('control: gasto abierto, pago cerrado y cambia solo el gasto: se actualiza', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(600, 500, '2019-01-30')$$],
  '{"monto":600,"estado":"Parcial","saldo":100,"espera":false,"pagos":[[500,500,"2019-01-30"]]}'),
('control: con un pago cerrado de Fudo y otro de la app, el monto se actualiza como siempre', 'C', array[$$sync pg_temp.base(null, pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC1', 300, '2019-01-30'))))$$, 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('C'), '2019-02-15', 'Efectivo', 'ZZ Caja 1', null, 200)$$, 'select pg_temp.cron()', $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.base(null, pg_temp.it('C', 800, jsonb_build_array(pg_temp.pg('pC1', 200, '2019-01-30'))))$$],
  '{"monto":800,"estado":"Parcial","saldo":300,"espera":false}'),
-- Borran un pago y cargan otro en su lugar, y uno de los dos es de un mes cerrado: esperan juntos
('reemplazo: el pago borrado es de un mes cerrado: no se duplica', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(500, 500, '2019-01-31', 'pX')$$, $$sync pg_temp.b(500, 500, '2019-01-31', 'pX')$$],
  '{"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-01-30"]],"anulados":0,"meses":["2019-01"]}'),
('reemplazo: el pago borrado es de un mes cerrado y se reabre', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(500, 500, '2019-01-31', 'pX')$$, $$select pg_temp.mes('2019-01', 'abierto')$$, $$sync pg_temp.b(500, 500, '2019-01-31', 'pX')$$],
  '{"estado":"Pagado","saldo":0,"caja":-500,"espera":false,"pagos":[[500,500,"2019-01-31"]],"anulados":1,"meses":[]}'),
('reemplazo: gasto y pago borrado en un mes cerrado, el nuevo en uno abierto', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(500, 500, '2019-03-05', 'pX')$$],
  '{"estado":"Pagado","caja":-500,"espera":true,"pagos":[[500,500,"2019-02-11"]],"anulados":0,"meses":["2019-02"]}'),
('reemplazo: el nuevo es de un mes cerrado: el que estaba no se anula', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(500, 500, '2019-02-20', 'pX')$$],
  '{"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-03-05"]],"anulados":0,"meses":["2019-02"]}'),
('reemplazo: gasto abierto que cambia, y el pago nuevo es de un mes cerrado', 'B', array[$$sync pg_temp.b(500, 500, '2019-04-05')$$, $$select pg_temp.mes('2019-03', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-20', 'pX')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"caja":-500,"espera":true,"pagos":[[500,500,"2019-04-05"]],"anulados":0,"meses":["2019-03"]}'),
('reemplazo: gasto abierto que cambia, el pago nuevo es de un mes cerrado y se reabre', 'B', array[$$sync pg_temp.b(500, 500, '2019-04-05')$$, $$select pg_temp.mes('2019-03', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-20', 'pX')$$, $$select pg_temp.mes('2019-03', 'abierto')$$, $$sync pg_temp.b(400, 400, '2019-03-20', 'pX')$$],
  '{"monto":400,"estado":"Pagado","saldo":0,"caja":-400,"espera":false,"pagos":[[400,400,"2019-03-20"]],"anulados":1}'),
('reemplazo: de dos pagos borran el del mes cerrado; el otro se corrige igual', 'C', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base(null, pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC9', 300, '2019-03-08'), pg_temp.pg('pC2', 250, '2019-03-02'))))$$],
  '{"estado":"Parcial","saldo":350,"espera":true,"pagos":[[300,300,"2019-02-11"],[250,250,"2019-03-02"]],"anulados":0}'),
('control: se suma un pago y los que estaban siguen: entra aunque haya uno de un mes cerrado', 'C', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.base(null, pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC1', 300), pg_temp.pg('pC2', 200, '2019-03-02'), pg_temp.pg('pC3', 400, '2019-03-09'))))$$],
  '{"estado":"Pagado","saldo":0,"espera":false,"pagos":[[300,300,"2019-02-11"],[200,200,"2019-03-02"],[400,400,"2019-03-09"]]}'),
-- Qué mes nombra el aviso y en cuál lo cuenta «Cerrar mes»
('aviso: gasto abierto con el pago en uno cerrado: nombra el del pago', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.b(500, 450, '2019-01-30')$$],
  '{"espera":true,"meses":["2019-01"],"conteo":{"2019-01":1}}'),
('aviso: el pago de un mes cerrado ya no figura: nombra el del pago', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.base(pg_temp.it('B', 500, '[]'))$$],
  '{"espera":true,"meses":["2019-01"],"conteo":{"2019-01":1}}'),
('aviso: mueven el pago a un mes cerrado: nombra el de la fecha nueva', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync pg_temp.b(500, 500, '2019-02-20')$$],
  '{"espera":true,"meses":["2019-02"]}'),
('aviso: gasto y pago en dos meses cerrados: nombra los dos', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$select pg_temp.mes('2019-03', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-05')$$],
  '{"monto":500,"espera":true,"meses":["2019-02","2019-03"],"conteo":{"2019-02":1,"2019-03":1}}'),
('aviso: de los dos reabren solo el del gasto: queda el del pago', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$select pg_temp.mes('2019-03', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'abierto')$$, $$sync pg_temp.b(400, 400, '2019-03-05')$$],
  '{"monto":500,"estado":"Pagado","saldo":0,"espera":true,"pagos":[[500,500,"2019-03-05"]],"meses":["2019-03"],"conteo":{"2019-02":1,"2019-03":1}}'),
('aviso: recién reabierto: ya no nombra ninguno, y se cuenta hasta que Fudo actualice', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(500, 450, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'abierto')$$],
  '{"espera":true,"meses":[],"conteo":{"2019-01":1}}'),
('aviso: cambia solo el gasto: nombra el del gasto', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.b(600, 500)'],
  '{"espera":true,"meses":["2019-02"],"conteo":{"2019-02":1}}'),
('aviso: mueven el gasto a un mes cerrado: nombra el de la fecha nueva', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.base(pg_temp.it('B', 500, jsonb_build_array(pg_temp.pg('pB', 500)), '2019-01-20'))$$],
  '{"espera":true,"meses":["2019-01"]}'),
('aviso: lo cancelan en Fudo: nombra el del gasto, no el del pago', 'B', array[$$sync pg_temp.b(500, 500, '2019-03-05')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, $$select pg_temp.mes('2019-03', 'cerrado')$$, $$sync pg_temp.base(pg_temp.it('B', 500, '[]') || '{"cancelado":true}')$$],
  '{"espera":true,"estado":"Pagado","meses":["2019-02"]}'),
('aviso: el gasto ya no figura en Fudo: nombra el del gasto', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, $$sync jsonb_build_array(pg_temp.it('A', 1000, '[]'))$$],
  '{"espera":true,"estado":"Pagado","meses":["2019-02"]}'),
('aviso: sin nada en espera no nombra ninguno', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$], '{"espera":false,"meses":[],"conteo":{}}');

-- El historial: lo que espera se anota una vez, y otra cuando cambia o deja de esperar
insert into _esc (caso, gasto, pasos, espera) values
('historial: gasto abierto, pago cerrado: tres veces lo mismo, una línea', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$do $x$ begin if (select sum((resumen->>'en_espera')::int) from gastos_fudo_sync where local = 'ZZ LOCAL') <> 3 then raise exception 'conteo de en espera'; end if; end $x$ $$],
  '{"espera":true,"esperas":1,"monto":500}'),
('historial: gasto cerrado y cambia solo el pago: tres veces lo mismo, una línea', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.b(500, 450)', 'sync pg_temp.b(500, 450)', 'sync pg_temp.b(500, 450)', $$do $x$ begin if (select sum((resumen->>'en_espera')::int) from gastos_fudo_sync where local = 'ZZ LOCAL') <> 3 then raise exception 'conteo de en espera'; end if; end $x$ $$],
  '{"espera":true,"esperas":1,"pagos":[[500,500,"2019-02-11"]]}'),
('historial: control: gasto cerrado que cambia: tres veces lo mismo, una línea', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.b(600, 500)', 'sync pg_temp.b(600, 500)', 'sync pg_temp.b(600, 500)', $$do $x$ begin if (select sum((resumen->>'en_espera')::int) from gastos_fudo_sync where local = 'ZZ LOCAL') <> 3 then raise exception 'conteo de en espera'; end if; end $x$ $$],
  '{"espera":true,"esperas":1,"monto":500}'),
('historial: gasto abierto, pago cerrado: Fudo cambia otra vez, otra línea', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$sync pg_temp.b(300, 300, '2019-01-30')$$, $$sync pg_temp.b(300, 300, '2019-01-30')$$],
  '{"espera":true,"esperas":2,"monto":500}'),
('historial: gasto cerrado y cambia solo el pago: Fudo cambia otra vez, otra línea', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.b(500, 450)', 'sync pg_temp.b(500, 420)', 'sync pg_temp.b(500, 420)'],
  '{"espera":true,"esperas":2}'),
('historial: gasto abierto, pago cerrado: se reabre y se limpia', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'abierto')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$],
  '{"espera":false,"esperas":2,"monto":400,"salteados":3,"meses":[]}'),
('historial: gasto abierto, pago cerrado: lo cancelan en Fudo y se limpia', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$sync pg_temp.b(400, 400, '2019-01-30')$$, $$do $x$ begin if not exists (select 1 from gastos where id = pg_temp.gid('B') and fudo_espera is not null) then raise exception 'no quedó en espera'; end if; end $x$ $$, $$sync pg_temp.base(pg_temp.it('B', 400, '[]') || '{"cancelado":true}')$$],
  '{"espera":false,"esperas":2,"estado":"Anulado"}'),
('historial: gasto abierto, pago cerrado: lo pagan en la app y se limpia', 'C', array[$$sync pg_temp.base(null, pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC1', 300, '2019-01-30'))))$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.base(null, pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC1', 250, '2019-01-30'))))$$, $$do $x$ begin if not exists (select 1 from gastos where id = pg_temp.gid('C') and fudo_espera is not null) then raise exception 'no quedó en espera'; end if; end $x$ $$, 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('C'), '2019-03-15', 'Efectivo', 'ZZ Caja 1', null, 200)$$, 'select pg_temp.cron()', $$sync pg_temp.base(null, pg_temp.it('C', 900, jsonb_build_array(pg_temp.pg('pC1', 250, '2019-01-30'))))$$],
  '{"espera":false,"esperas":2,"estado":"Parcial","saldo":400}'),
('historial: gasto cerrado y cambia solo el pago: lo pagan en la app y se limpia', 'C', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.c(250, 200)', $$do $x$ begin if not exists (select 1 from gastos where id = pg_temp.gid('C') and fudo_espera is not null) then raise exception 'no quedó en espera'; end if; end $x$ $$, 'select pg_temp.app()', $$select gastos_registrar_pago(pg_temp.gid('C'), '2019-03-15', 'Efectivo', 'ZZ Caja 1', null, 200)$$, 'select pg_temp.cron()', 'sync pg_temp.c(250, 200)'],
  '{"espera":false,"esperas":2,"estado":"Parcial","saldo":200}'),
('historial: gasto cerrado y cambia solo el pago: lo cancelan en Fudo y espera eso', 'B', array['sync pg_temp.base()', $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.b(500, 450)', $$sync pg_temp.base(pg_temp.it('B', 500, '[]') || '{"cancelado":true}')$$],
  '{"espera":true,"esperas":2,"estado":"Pagado"}'),
('historial: gasto cerrado y anulado: lo descancelan, lo vuelven a cancelar y se limpia', 'B', array['sync pg_temp.base()', $$sync pg_temp.base(pg_temp.it('B', 500, '[]') || '{"cancelado":true}')$$, $$select pg_temp.mes('2019-02', 'cerrado')$$, 'sync pg_temp.base()', $$do $x$ begin if not exists (select 1 from gastos where id = pg_temp.gid('B') and fudo_espera is not null) then raise exception 'no quedó en espera'; end if; end $x$ $$, $$sync pg_temp.base(pg_temp.it('B', 500, '[]') || '{"cancelado":true}')$$],
  '{"espera":false,"esperas":2,"estado":"Anulado"}'),
('historial: reemplazo que espera: tres veces lo mismo, una línea', 'B', array[$$sync pg_temp.b(500, 500, '2019-01-30')$$, $$select pg_temp.mes('2019-01', 'cerrado')$$, $$sync pg_temp.b(500, 500, '2019-01-31', 'pX')$$, $$sync pg_temp.b(500, 500, '2019-01-31', 'pX')$$, $$sync pg_temp.b(500, 500, '2019-01-31', 'pX')$$, $$do $x$ begin if (select sum((resumen->>'en_espera')::int) from gastos_fudo_sync where local = 'ZZ LOCAL') <> 3 then raise exception 'conteo de en espera'; end if; end $x$ $$],
  '{"espera":true,"esperas":1,"anulados":0}');

do $$
declare e record; f jsonb; v_dif text;
begin
  for e in select * from _esc order by n loop
    f := pg_temp.correr(e.gasto, e.pasos, e.espera ? 'conteo');
    select string_agg(k || ' ' || coalesce(f->>k, 'null') || ' (va ' || (e.espera->>k) || ')', ' · ') into v_dif
      from jsonb_object_keys(e.espera) k where f->k is distinct from e.espera->k;
    insert into _r (caso, ok, detalle) values (e.caso, not f ? 'error' and v_dif is null,
      coalesce('error: ' || (f->>'error') || ' en ' || (f->>'paso'), v_dif, ''));
  end loop;
end $$;
