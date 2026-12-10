-- ============================================================================
-- Gastos G6, correcciones del QA (2026-12-10). Épica Gastos y pagos.
--
-- - El historial de cambios también lo lee quien tiene «Registrar … cheques»
--   (tesoreria.gestionar) sin «Ver cuentas…» (tesoreria.ver): _tesoreria_ver()
--   incluye las dos. Antes veía el historial de cada cheque vacío.
-- Down: docs/gastos/down/20261210150000_gastos_cheques_qa.sql
-- ============================================================================

drop policy if exists "historial_cambios_lectura" on public.historial_cambios;
create policy "historial_cambios_lectura" on public.historial_cambios for select to authenticated
  using ((select es_admin()) or (select tiene_permiso('gastos.pagar')) or (select _tesoreria_ver()));
