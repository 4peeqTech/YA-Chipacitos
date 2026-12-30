-- Down de 20261209180000_gastos_cuentas (G4). Borra movimientos y ajustes cargados.
-- «Mixto» vuelve a quedar disponible, estuviera borrada o apagada. El gasto de prueba borrado en dev no vuelve (está en historial_cambios).
begin;
-- Si ya se aplicó 20261210100000, correr antes su down.
drop function if exists public.cuentas_guardar(uuid, jsonb);
drop function if exists public.ajustes_anular(uuid, text);
drop function if exists public.cuentas_ajustar_saldo(uuid, date, numeric, text);
drop function if exists public.movimientos_anular(uuid, text);
drop function if exists public.movimientos_registrar(date, uuid, uuid, numeric, text, text);
drop function if exists public._cuenta_con_saldo(uuid, date);
drop function if exists public.cuentas_movimientos(uuid, date, date);
drop function if exists public.cuentas_resumen();
drop function if exists public.cuentas_saldo(uuid, date);
drop view if exists public.v_cuentas_movimientos;
drop table if exists public.ajustes_saldo;
drop table if exists public.movimientos_cuentas;
drop trigger if exists formas_pago_historial on public.formas_pago;

alter table public.formas_pago drop constraint if exists formas_pago_tipo_check;
alter table public.formas_pago drop column if exists tipo;
insert into public.formas_pago (nombre) values ('Mixto') on conflict (nombre) do update set activo = true;
-- «Cta. Cte.» y «Tarj. Débito» se dejan: no molestan y las usa FUDO.

drop policy if exists "cajas_lectura" on public.cajas;
alter table public.cajas drop constraint if exists cajas_tipo_check;
alter table public.cajas drop constraint if exists cajas_saldo_inicial_check;
alter table public.cajas
  drop column if exists tipo,
  drop column if exists unidad,
  drop column if exists razon_social_id,
  drop column if exists banco,
  drop column if exists alias_cbu,
  drop column if exists saldo_inicial,
  drop column if exists saldo_inicial_fecha,
  drop column if exists updated_at;

drop function if exists public._hoy_ar();
drop function if exists public._tesoreria_gestionar();
drop function if exists public._tesoreria_ver();
-- historial_registrar queda con el chequeo de app.sin_historial (es inofensivo).

delete from supabase_migrations.schema_migrations where version = '20261209180000';
commit;
