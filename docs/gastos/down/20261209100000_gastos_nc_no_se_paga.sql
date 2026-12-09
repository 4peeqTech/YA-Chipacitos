-- Down de 20261209100000_gastos_nc_no_se_paga.
begin;
drop trigger if exists gastos_pagos_no_a_nc on public.gastos_pagos;
drop function if exists public._gastos_pago_no_a_nc();
delete from supabase_migrations.schema_migrations where version = '20261209100000';
commit;
