-- Down de 20261208140000_gastos_carga. Se pierden el comprobante, el desglose,
-- el reparto, los vencimientos y la anulación con motivo de cada gasto.
--
-- Después de este archivo, volver a aplicar estas definiciones, que son las de
-- antes de G3:
--   - gastos_guardar (la firma vieja), gastos_listar, gastos_resumen y
--     gastos_recurrente_guardar: 20261111180000_gastos_cuentas.sql
--   - gastos_pendientes_resumen: 20261104120000_gastos_f2_listado.sql
--   - gastos_eliminar: 20261105150000_gastos_f4_recurrentes.sql
--   - v_gastos: 20261111190000_gastos_fudo_equivalencias.sql (antes, el drop de abajo)
begin;
drop function if exists public.gastos_guardar(uuid, date, text, text, uuid, numeric, text, text, jsonb, date, jsonb, text, text, jsonb, jsonb, text);
drop function if exists public.gastos_anular(uuid, text);
drop function if exists public.gastos_posibles_duplicados(uuid, text, numeric, date, uuid);
drop function if exists public.gastos_listar(date, date, text, text, text, text, text, text);
drop function if exists public.gastos_resumen(date, date, text, text, text, text, text);
drop function if exists public.gastos_pendientes_resumen(date, date, text, text);
drop view if exists public.v_gastos;
drop view if exists public.v_gastos_costo_unidad;
drop trigger if exists gastos_vencimiento_unico on public.gastos;
drop function if exists public._gastos_vencimiento_unico();
drop function if exists public._gastos_vencimientos_guardar(uuid, numeric, jsonb);
drop function if exists public._gastos_vencimientos_por_plazo(uuid, date, numeric, date);
drop function if exists public._gastos_reparto_guardar(uuid, text, numeric, jsonb);
drop function if exists public._gastos_unidad_ri(text);
drop function if exists public._comprobante_normalizar(text);
drop table if exists public.gastos_vencimientos;
drop table if exists public.gastos_reparto;
-- Los anulados con motivo siguen anulados (estado), sin el motivo.
alter table public.gastos
  drop constraint if exists gastos_comprobante_tipo_check,
  drop constraint if exists gastos_sin_factura_motivo_check,
  drop constraint if exists gastos_desglose_check,
  drop column if exists comprobante_tipo, drop column if exists comprobante_numero, drop column if exists comprobante_motivo,
  drop column if exists sin_proveedor_motivo, drop column if exists neto, drop column if exists iva_21,
  drop column if exists iva_10_5, drop column if exists iva_27, drop column if exists percep_iva,
  drop column if exists percep_iibb, drop column if exists otros_impuestos, drop column if exists anulado_en,
  drop column if exists anulado_por, drop column if exists anulado_motivo, drop column if exists en_espera;
drop index if exists public.gastos_proveedor_fecha_idx;
delete from supabase_migrations.schema_migrations where version = '20261208140000';
commit;
