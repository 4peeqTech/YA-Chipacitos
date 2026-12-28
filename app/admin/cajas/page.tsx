import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import CuentasParametrosClient from './CuentasParametrosClient'
import type { CuentaParam } from './ModalCuenta'

export const metadata = { title: 'Cuentas | YA! Chipacitos' }

// Parámetros › Cuentas (G4). La tabla se sigue llamando `cajas` (hay FK por nombre).
export default async function CuentasParametrosPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  // 22-12: «Agregar cuenta» de Tesorería › Cuentas llega con ?nueva=1 y abre el alta.
  const nueva = (await searchParams).nueva === '1'
  const supabase = await createClientTipado()
  const [{ data: cuentas, error }, { data: unidades, error: errorUnidades }] = await Promise.all([
    supabase.from('cajas')
      .select('id, nombre, activo, tipo, unidad, banco, alias_cbu, saldo_inicial, saldo_inicial_fecha, dia_cierre')
      .order('nombre'),
    supabase.from('locales_config').select('sucursal, activo, orden, razones_sociales(nombre)').order('orden'),
  ])
  return (
    <CuentasParametrosClient
      cuentas={(cuentas ?? []) as CuentaParam[]}
      errorCarga={error ? 'No pudimos traer las cuentas. Recargá la página.' : errorUnidades ? 'No pudimos traer las unidades. Recargá la página.' : null}
      unidades={(unidades ?? []).map(u => ({ nombre: u.sucursal, activa: u.activo !== false, razonSocial: u.razones_sociales?.nombre ?? null }))}
      hoy={hoyISOArgentina()}
      nueva={nueva}
    />
  )
}
