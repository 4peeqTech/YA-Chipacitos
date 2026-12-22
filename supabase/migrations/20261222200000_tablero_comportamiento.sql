-- T9 del plan de cierre de Gastos: el Resumen por local como estado de resultados.
-- Cada agrupación del Tablero (plan_cuentas.tablero_locales / tablero_fabrica) se marca
-- variable, fija o fuera del resultado. Es la propuesta del plan; Nico la corrige acá,
-- en un solo lugar. Una agrupación que no esté en esta tabla sale como «sin clasificar».
-- Reversión: docs/gastos/down/20261222200000_tablero_comportamiento.sql

create table if not exists public.tablero_comportamiento (
  tablero text not null check (tablero in ('locales', 'fabrica')),
  agrupacion text not null check (btrim(agrupacion) <> ''),
  comportamiento text not null check (comportamiento in ('variable', 'fijo', 'fuera')),
  orden smallint not null default 0,
  primary key (tablero, agrupacion)
);

comment on table public.tablero_comportamiento is
  'Resumen por local (T9): si cada agrupación del Tablero es costo variable, gasto fijo o queda fuera del resultado.';

alter table public.tablero_comportamiento enable row level security;

drop policy if exists tablero_comportamiento_lee on public.tablero_comportamiento;
create policy tablero_comportamiento_lee on public.tablero_comportamiento
  for select to authenticated using (true);

drop policy if exists tablero_comportamiento_cambia on public.tablero_comportamiento;
create policy tablero_comportamiento_cambia on public.tablero_comportamiento
  for all to authenticated
  using ((select _tesoreria_gestionar()))
  with check ((select _tesoreria_gestionar()));

insert into public.tablero_comportamiento (tablero, agrupacion, comportamiento, orden) values
  -- Locales
  ('locales', 'Compras a fábrica', 'variable', 1),
  ('locales', 'Otras compras', 'variable', 2),
  ('locales', 'Comisiones', 'variable', 3),
  ('locales', 'Sueldos', 'fijo', 10),
  ('locales', 'Cargas sociales', 'fijo', 11),
  ('locales', 'Alquiler', 'fijo', 12),
  ('locales', 'Servicios', 'fijo', 13),
  ('locales', 'Impuestos', 'fijo', 14),
  ('locales', 'Otros gastos', 'fijo', 15),
  ('locales', 'Ventas', 'fuera', 90),
  ('locales', '¿Y la plata?: cuotas de préstamos y planes (capital)', 'fuera', 91),
  ('locales', '¿Y la plata?: inversiones', 'fuera', 92),
  ('locales', '¿Y la plata?: retiros del socio', 'fuera', 93),
  ('locales', 'No va al resultado', 'fuera', 94),
  ('locales', 'No va al Tablero (resultado antes de Ganancias)', 'fuera', 95),
  ('locales', '—', 'fuera', 99),
  -- Fábrica (también el depósito y la administración)
  ('fabrica', 'Materia prima e insumos', 'variable', 1),
  ('fabrica', 'Combustible y fletes', 'variable', 2),
  ('fabrica', 'Personal (unidad Adm. central → «Adm. central, marketing y otros»)', 'fijo', 10),
  ('fabrica', 'Servicios y alquiler', 'fijo', 11),
  ('fabrica', 'Mantenimiento', 'fijo', 12),
  ('fabrica', 'Honorarios, sistemas y seguros', 'fijo', 13),
  ('fabrica', 'Impuestos', 'fijo', 14),
  ('fabrica', 'Bancos, financieros e imprevistos', 'fijo', 15),
  ('fabrica', 'Administración central, marketing y otros', 'fijo', 16),
  ('fabrica', 'Ventas (por canal)', 'fuera', 90),
  ('fabrica', '¿Y la plata?: cuotas de préstamos y planes (capital)', 'fuera', 91),
  ('fabrica', '¿Y la plata?: inversiones', 'fuera', 92),
  ('fabrica', '¿Y la plata?: retiros del socio', 'fuera', 93),
  ('fabrica', 'No va al resultado', 'fuera', 94),
  ('fabrica', 'No va al Tablero (resultado antes de Ganancias)', 'fuera', 95),
  ('fabrica', '—', 'fuera', 99)
on conflict (tablero, agrupacion) do nothing;
