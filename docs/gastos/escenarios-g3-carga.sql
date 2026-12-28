-- Escenarios de Gastos y pagos G3: carga del gasto.
-- Corre contra DEV en una transacción que se descarta:
--
--   npx supabase db query --remote=fafckqysyvtlslfnpzrh -f docs/gastos/escenarios-g3-carga.sql
--
-- Antes de aplicar las migraciones: "begin;" + 20261208140000_gastos_carga.sql + 20261209100000_gastos_nc_no_se_paga.sql
-- + este archivo sin su "begin;".
-- Usuarios: qa-admin 37794588-426a-4699-85df-889b6b828e07, qa-local 93b4b0a1-a7c2-4932-a17e-9be77de9dc60.
-- Cuenta de gasto: 5.1.01.01. YA! PARAGUAY se vuelve RI dentro de la transacción.
begin;
create temp table _r (n serial, caso text, ok boolean, detalle text);
grant all on _r to authenticated, service_role;
grant usage on sequence _r_n_seq to authenticated, service_role;

create function pg_temp.como(p uuid) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', p::text, true);
  perform set_config('request.jwt.claims', json_build_object('sub', p, 'role', 'authenticated')::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin
  execute p_sql;
  return null;
exception when others then
  return sqlerrm;
end $$;

-- Preparación (como postgres): Paraguay responsable inscripto.
insert into razones_sociales (nombre, cuit, condicion_iva) values ('QA RI', '33-71770212-9', 'RI');
update locales_config set razon_social_id = (select id from razones_sociales where nombre = 'QA RI') where sucursal = 'YA! PARAGUAY';

insert into _r (caso, ok, detalle) values
  ('01 número con guion', _comprobante_normalizar('1-123') = '0001-00000123', _comprobante_normalizar('1-123')),
  ('02 número con espacio y PV de 5', _comprobante_normalizar('00002 00000045') = '00002-00000045', _comprobante_normalizar('00002 00000045')),
  ('03 número pegado', _comprobante_normalizar('000100000123') = '0001-00000123', _comprobante_normalizar('000100000123')),
  ('04 ticket corto', _comprobante_normalizar('#123') = '123', _comprobante_normalizar('#123'));

select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');

do $$
declare
  v_prov uuid; v_g uuid; v_nc uuid; v_931 uuid; v_fp uuid; g record; e text; n int; x record;
begin
  v_prov := proveedores_alta_rapida('QA Prov G3', '20-99999990-6', '5.1.01.01');
  perform proveedores_guardar(v_prov, '{"plazos_cuotas": [30, 60, 90]}'::jsonb);

  -- Factura A de $121.000: en Paraguay (RI) cuesta 100.000
  v_g := gastos_guardar(null, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', v_prov, 121000, 'Transferencia', 'QA G3',
    null, null, '{"tipo": "A", "numero": "1-555", "neto": 100000, "iva_21": 21000}'::jsonb);
  select * into g from v_gastos where id = v_g;
  insert into _r (caso, ok, detalle) values ('05 Factura A en unidad RI: costo sin IVA', g.costo = 100000 and g.monto = 121000, g.costo::text);
  insert into _r (caso, ok, detalle) values ('06 número normalizado y período por defecto', g.comprobante_numero = '0001-00000555' and g.periodo = '2026-11', g.comprobante_numero || ' ' || g.periodo);
  insert into _r (caso, ok, detalle) values ('07 vencimientos del plazo 30/60/90',
    jsonb_array_length(g.vencimientos) = 3 and (g.vencimientos->0->>'importe')::numeric = 40333.33
      and (g.vencimientos->2->>'importe')::numeric = 40333.34 and g.fecha_vencimiento = date '2026-12-10',
    g.vencimientos::text);

  -- La misma Factura A en Goya (no RI) cuesta 121.000
  e := pg_temp.err(format($q$select gastos_guardar(null, '2026-11-11', 'YA! GOYA', '5.1.01.01', %L, 121000, 'Transferencia', null,
    null, null, '{"tipo": "A", "numero": "1-556", "neto": 100000, "iva_21": 21000}'::jsonb)$q$, v_prov));
  select costo into x from v_gastos where comprobante_numero = '0001-00000556';
  insert into _r (caso, ok, detalle) values ('08 Factura A en unidad no RI: costo con IVA', e is null and x.costo = 121000, coalesce(e, x.costo::text));

  -- Desglose que no suma
  e := pg_temp.err(format($q$select gastos_guardar(null, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', %L, 121000, 'Transferencia', null,
    null, null, '{"tipo": "A", "numero": "1-557", "neto": 100000, "iva_21": 20000}'::jsonb)$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('09 desglose que no suma: rechazado', e like 'El neto, el IVA y los impuestos suman%', e);

  -- Sin proveedor
  e := pg_temp.err($q$select gastos_guardar(null, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', null, 500, 'Efectivo', null,
    null, null, '{"tipo": "ticket"}'::jsonb)$q$);
  insert into _r (caso, ok, detalle) values ('10 sin proveedor y sin motivo: rechazado', e like 'Elegí el proveedor%', e);
  e := pg_temp.err($q$select gastos_guardar(null, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', null, 500, 'Efectivo', null,
    null, null, '{"tipo": "ticket"}'::jsonb, 'Compra en la verdulería sin ticket')$q$);
  insert into _r (caso, ok, detalle) values ('11 sin proveedor con motivo: se guarda', e is null, e);

  -- Sin factura sin motivo / sin comprobante
  e := pg_temp.err(format($q$select gastos_guardar(null, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', %L, 500, 'Efectivo', null,
    null, null, '{"tipo": "sin_factura"}'::jsonb)$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('12 sin factura y sin motivo: rechazado', e = 'Contá por qué no hay factura.', e);
  e := pg_temp.err(format($q$select gastos_guardar(null, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', %L, 500, 'Efectivo')$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('13 alta sin comprobante: rechazado', e = 'Elegí el tipo de comprobante.', e);

  -- F.931 repartido 60/40
  v_931 := gastos_guardar(null, '2026-11-12', 'YA! PARAGUAY', '5.1.01.01', v_prov, 100000, 'Transferencia', null,
    null, null, '{"tipo": "sin_factura", "motivo": "F.931"}'::jsonb, null, '2026-10',
    '[{"unidad": "YA! PARAGUAY", "porcentaje": 60}, {"unidad": "YA! CORDOBA", "porcentaje": 40}]'::jsonb,
    '[{"fecha": "2026-11-15", "importe": 100000}]'::jsonb);
  select string_agg(unidad || '=' || costo, ', ' order by unidad) as d,
         sum(costo) filter (where unidad = 'YA! PARAGUAY') as py, sum(costo) filter (where unidad = 'YA! CORDOBA') as co, sum(costo) as total
    into x from v_gastos_costo_unidad where gasto_id = v_931;
  insert into _r (caso, ok, detalle) values ('14 F.931 60/40: cada unidad su parte y el total coincide', x.py = 60000 and x.co = 40000 and x.total = 100000, x.d);
  select * into g from gastos where id = v_931;
  insert into _r (caso, ok, detalle) values ('15 período elegido y vencimiento a mano', g.periodo = '2026-10' and g.fecha_vencimiento = '2026-11-15', g.periodo);

  e := pg_temp.err(format($q$select gastos_guardar(null, '2026-11-12', 'YA! PARAGUAY', '5.1.01.01', %L, 100000, 'Transferencia', null,
    null, null, '{"tipo": "ticket"}'::jsonb, null, null, '[{"unidad": "YA! PARAGUAY", "porcentaje": 60}, {"unidad": "YA! CORDOBA", "porcentaje": 30}]'::jsonb)$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('16 reparto que no da 100: rechazado', e like 'El reparto suma 90.00 %%', e);
  e := pg_temp.err(format($q$select gastos_guardar(null, '2026-11-12', 'YA! PARAGUAY', '5.1.01.01', %L, 100000, 'Transferencia', null,
    null, null, '{"tipo": "ticket"}'::jsonb, null, null, null, '[{"fecha": "2026-12-01", "importe": 50000}, {"fecha": "2026-12-15", "importe": 40000}]'::jsonb)$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('17 vencimientos que no suman: rechazado', e like 'Los vencimientos suman%', e);
  e := pg_temp.err(format($q$select gastos_guardar(null, '2026-11-12', 'YA! PARAGUAY', '5.1.01.01', %L, 100000, 'Transferencia', null,
    null, null, '{"tipo": "ticket"}'::jsonb, null, '2026-13')$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('18 período inválido: rechazado', e like 'El período va como AAAA-MM%', e);

  -- Duplicados
  select count(*) filter (where motivo = 'numero') as num, count(*) filter (where motivo = 'importe') as imp into x
  from gastos_posibles_duplicados(v_prov, '0001-555', null, null, null);
  insert into _r (caso, ok, detalle) values ('19 duplicado por número', x.num = 1, x.num || '/' || x.imp);
  select count(*) as n into x from gastos_posibles_duplicados(v_prov, null, 121000, '2026-11-14', null);
  insert into _r (caso, ok, detalle) values ('20 duplicado por importe a menos de 7 días', x.n = 2, x.n::text);
  select count(*) as n into x from gastos_posibles_duplicados(v_prov, null, 121000, '2026-11-25', null);
  insert into _r (caso, ok, detalle) values ('21 a más de 7 días no avisa', x.n = 0, x.n::text);

  -- Nota de crédito: resta
  v_nc := gastos_guardar(null, '2026-11-13', 'YA! PARAGUAY', '5.1.01.01', v_prov, 12100, 'Transferencia', null,
    null, null, '{"tipo": "NC", "numero": "1-9", "neto": 10000, "iva_21": 2100}'::jsonb);
  select * into g from v_gastos where id = v_nc;
  insert into _r (caso, ok, detalle) values ('22 nota de crédito: signo y costo negativos', g.signo = -1 and g.costo = -10000, g.costo::text);
  e := pg_temp.err(format($q$select gastos_registrar_pago(%L, '2026-11-20', 'Efectivo', 'Paraguay', null, 100)$q$, v_nc));
  insert into _r (caso, ok, detalle) values ('22b una NC no se paga', e like 'Una nota de crédito no se paga%', e);
  e := pg_temp.err(format($q$select gastos_guardar(null, '2026-11-13', 'YA! PARAGUAY', '5.1.01.01', %L, 500, 'Transferencia', null,
    '{"fecha_pago": "2026-11-13", "caja": "Paraguay"}'::jsonb, null, '{"tipo": "NC", "numero": "1-10"}'::jsonb)$q$, v_prov));
  insert into _r (caso, ok, detalle) values ('22c una NC no se carga ya pagada', e like 'Una nota de crédito no se paga%', e);
  -- Una factura con pagos no se pasa a NC (el pago quedaría adentro de algo «a favor»)
  -- Desde G5 «Ya está pagado» pide forma y cuenta coherentes: Paraguay es una caja de efectivo.
  v_fp := gastos_guardar(null, '2026-11-13', 'YA! PARAGUAY', '5.1.01.01', v_prov, 5000, 'Efectivo', null,
    '{"fecha_pago": "2026-11-13", "caja": "Paraguay"}'::jsonb, null, '{"tipo": "B", "numero": "1-11"}'::jsonb);
  e := pg_temp.err(format($q$select gastos_guardar(%L, '2026-11-13', 'YA! PARAGUAY', '5.1.01.01', %L, 5000, 'Transferencia', null,
    null, null, '{"tipo": "NC", "numero": "1-11"}'::jsonb, null, null, null, null, 'QA pasa a NC')$q$, v_fp, v_prov));
  select comprobante_tipo into x from gastos where id = v_fp;
  insert into _r (caso, ok, detalle) values ('22d factura pagada: no se pasa a NC', e like 'Este gasto tiene pagos: anulalos%' and x.comprobante_tipo = 'B', coalesce(e, 'sin error') || ' / ' || x.comprobante_tipo);
  -- Sin pagos sí se puede
  v_fp := gastos_guardar(null, '2026-11-13', 'YA! PARAGUAY', '5.1.01.01', v_prov, 5000, 'Transferencia', null,
    null, null, '{"tipo": "B", "numero": "1-12"}'::jsonb);
  e := pg_temp.err(format($q$select gastos_guardar(%L, '2026-11-13', 'YA! PARAGUAY', '5.1.01.01', %L, 5000, 'Transferencia', null,
    null, null, '{"tipo": "NC", "numero": "1-12"}'::jsonb)$q$, v_fp, v_prov));
  select comprobante_tipo into x from gastos where id = v_fp;
  insert into _r (caso, ok, detalle) values ('22e factura sin pagos: sí se pasa a NC', e is null and x.comprobante_tipo = 'NC', coalesce(e, x.comprobante_tipo));

  -- Editar con pagos pide motivo; anular
  -- Desde G5 la forma tiene que coincidir con la cuenta: Paraguay es una caja de efectivo.
  perform gastos_registrar_pago(v_g, '2026-11-20', 'Efectivo', 'Paraguay', null, 1000);
  e := pg_temp.err(format($q$select gastos_guardar(%L, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', %L, 121000, 'Transferencia', 'otro texto',
    null, null, '{"tipo": "A", "numero": "1-555", "neto": 100000, "iva_21": 21000}'::jsonb)$q$, v_g, v_prov));
  insert into _r (caso, ok, detalle) values ('23 editar con pagos sin motivo: rechazado', e like 'Este gasto ya tiene pagos%', e);
  perform gastos_guardar(v_g, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', v_prov, 121000, 'Transferencia', 'otro texto',
    null, null, '{"tipo": "A", "numero": "1-555", "neto": 100000, "iva_21": 21000}'::jsonb, null, null, null, null, 'Corregí la observación');
  select count(*) into n from historial_cambios where tabla = 'gastos' and registro_id = v_g::text and motivo = 'Corregí la observación';
  insert into _r (caso, ok, detalle) values ('24 editar con motivo: queda en el historial', n = 1, n::text);
  e := pg_temp.err(format($q$select gastos_anular(%L, 'Cargado dos veces')$q$, v_g));
  insert into _r (caso, ok, detalle) values ('25 anular con pagos: rechazado', e like 'Este gasto tiene pagos%', e);
  e := pg_temp.err(format($q$select gastos_anular(%L, '')$q$, v_931));
  insert into _r (caso, ok, detalle) values ('26 anular sin motivo: rechazado', e like 'Contá por qué%', e);
  perform gastos_anular(v_931, 'Era de otro mes');
  select * into g from v_gastos where id = v_931;
  select count(*) into n from historial_cambios where tabla = 'gastos' and registro_id = v_931::text and accion = 'anulacion' and motivo = 'Era de otro mes';
  insert into _r (caso, ok, detalle) values ('27 anulado: no suma, queda en el historial con motivo',
    g.estado = 'Anulado' and g.costo = 0 and g.anulado_motivo = 'Era de otro mes' and n = 1, g.estado || ' ' || n);

  -- Recurrente sin proveedor
  e := pg_temp.err($q$select gastos_recurrente_guardar(null, 'QA Alquiler', 'YA! PARAGUAY', '5.1.01.01', null, 1000, false, 'Transferencia', 5, false)$q$);
  insert into _r (caso, ok, detalle) values ('28 recurrente sin proveedor: rechazado', e like 'Elegí el proveedor%', e);
end $$;

-- 29. gastos_eliminar ya no existe
insert into _r (caso, ok, detalle)
select '29 gastos_eliminar ya no existe', not exists (select 1 from pg_proc where proname = 'gastos_eliminar'), null;

-- 30. Un gasto que entra por otro camino (como Fudo) arranca con un vencimiento
reset role;
do $$
declare v uuid; n int; i numeric;
begin
  insert into gastos (fecha, local, monto, forma_pago, estado, origen, fudo_id)
  values ('2026-11-10', 'YA! PARAGUAY', 777, 'Cta. Cte.', 'Pendiente de pago', 'fudo', 'qa-g3-1') returning id into v;
  select count(*), max(importe) into n, i from gastos_vencimientos where gasto_id = v;
  insert into _r (caso, ok, detalle) values ('30 gasto de Fudo: un vencimiento por el total', n = 1 and i = 777, n || ' ' || i);
  update gastos set monto = 800 where id = v;
  select max(importe) into i from gastos_vencimientos where gasto_id = v;
  insert into _r (caso, ok, detalle) values ('31 el vencimiento único sigue al monto', i = 800, i::text);
end $$;

-- 32. Un usuario de local no carga gastos
select pg_temp.como('93b4b0a1-a7c2-4932-a17e-9be77de9dc60');
insert into _r (caso, ok, detalle)
select '32 local: no carga gastos', e like 'Solo un administrador%', e
from (select pg_temp.err($q$select gastos_guardar(null, '2026-11-10', 'YA! PARAGUAY', '5.1.01.01', null, 500, 'Efectivo', null, null, null, '{"tipo": "ticket"}'::jsonb, 'x')$q$) e) s;

-- 33. Una NC no cuenta como gasto sin pagar ni como vencida (el total sí la resta).
-- v_gastos filtra por el usuario: se mide como Admin QA; el vencimiento se corre como postgres.
reset role;
create temp table _nc (id uuid, vencidos bigint);
grant all on _nc to authenticated, service_role;
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
insert into _nc
select (select g.id from v_gastos g where g.proveedor_nombre = 'QA Prov G3' and g.comprobante_tipo = 'NC' and g.comprobante_numero = '0001-00000009'),
       (select vencidos from gastos_pendientes_resumen(null, null, 'YA! PARAGUAY', null));
reset role;
update gastos set fecha_vencimiento = current_date - 10 where id = (select id from _nc);
select pg_temp.como('37794588-426a-4699-85df-889b6b828e07');
do $$
declare c record; despues record; vg record; nl bigint; nv bigint; t numeric; pc bigint;
begin
  select * into c from _nc;
  select * into despues from gastos_pendientes_resumen(null, null, 'YA! PARAGUAY', null);
  select vencido, fecha_vencimiento into vg from v_gastos where id = c.id;
  insert into _r (caso, ok, detalle) values ('33 NC vencida: no figura vencida', c.id is not null and vg.vencido = false and vg.fecha_vencimiento < current_date, coalesce(vg.vencido::text || ' ' || vg.fecha_vencimiento, 'no encontré la NC'));
  insert into _r (caso, ok, detalle) values ('34 NC vencida: no suma en Vencidos', despues.vencidos = c.vencidos, c.vencidos || ' → ' || despues.vencidos);
  select count(*) filter (where signo = 1), count(*) filter (where signo = -1), sum(signo * saldo) into nl, nv, t
  from gastos_listar(null, null, 'pendientes', 'YA! PARAGUAY', null, null, 'viejos');
  insert into _r (caso, ok, detalle) values ('35 Pendientes: la cantidad no cuenta las NC, el total sí las resta',
    nv >= 1 and despues.cantidad = nl and despues.total = t, despues.cantidad || '/' || nl || ' NC ' || nv || ' total ' || despues.total || '/' || t);
  insert into _r (caso, ok, detalle) values ('35b Pendientes: filas cuenta todo (para paginar)', despues.filas = nl + nv, despues.filas || '/' || (nl + nv));
  select count(*) into pc from v_gastos where estado in ('Pendiente de pago', 'Parcial') and signo = 1;
  insert into _r (caso, ok, detalle) values ('36 resumen de Gastos: pendientes_count sin NC',
    pc > 0 and (gastos_resumen()->>'pendientes_count')::bigint = pc, (gastos_resumen()->>'pendientes_count') || '/' || pc);
end $$;

reset role;
select n, caso, ok, detalle from _r order by n;
rollback;
