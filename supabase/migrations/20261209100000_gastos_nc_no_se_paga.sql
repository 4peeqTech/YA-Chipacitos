-- ============================================================================
-- Gastos G3, ajuste del QA (2026-12-09): una nota de crédito no se paga.
--
-- Una NC es plata a favor con el proveedor, no una deuda: no puede tener pagos
-- (ni «Ya está pagado» al cargarla ni Registrar pago). Se aplica contra
-- facturas en la agenda de pagos (G5). Un trigger cubre todos los caminos que
-- escriben gastos_pagos.
-- Down: docs/gastos/down/20261209100000_gastos_nc_no_se_paga.sql
-- ============================================================================
create or replace function public._gastos_pago_no_a_nc()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.anulado_en is null and exists (select 1 from gastos where id = new.gasto_id and comprobante_tipo = 'NC') then
    raise exception 'Una nota de crédito no se paga: es plata a favor con el proveedor y se descuenta al pagarle una factura.';
  end if;
  return new;
end;
$$;
drop trigger if exists gastos_pagos_no_a_nc on public.gastos_pagos;
create trigger gastos_pagos_no_a_nc before insert on public.gastos_pagos
  for each row execute function public._gastos_pago_no_a_nc();
