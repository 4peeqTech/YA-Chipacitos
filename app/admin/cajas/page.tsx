import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import CuentasParametrosClient, { type CuentaParam } from './CuentasParametrosClient'

export const metadata = { title: 'Cuentas | YA! Chipacitos' }

// Parámetros › Cuentas (G4). La tabla se sigue llamando `cajas` (hay FK por nombre).
export default async function CuentasParametrosPage({ searchParams }: { searchParams: Promise<Record<string, string | string[] | undefined>> }) {
  // 22-12: «Agregar cuenta» de Tesorería › Cuentas llega con ?nueva=1 y abre el alta.
  const nueva = (await searchParams).nueva === '1'
  const supabase = await createClientTipado()
  const [{ data: cuentas, error }, { data: unidades }, { data: razones }] = await Promise.all([
    supabase.from('cajas')
      .select('id, nombre, activo, tipo, unidad, razon_social_id, banco, alias_cbu, saldo_inicial, saldo_inicial_fecha, dia_cierre')
      .order('nombre'),
    supabase.from('locales_config').select('sucursal, activo, orden').order('orden'),
    supabase.from('razones_sociales').select('id, nombre, activo').order('nombre'),
  ])
  return (
    <CuentasParametrosClient
      cuentas={(cuentas ?? []) as CuentaParam[]}
      errorCarga={error ? 'No pudimos traer las cuentas. Recargá la página.' : null}
      unidades={(unidades ?? []).filter(u => u.activo !== false).map(u => u.sucursal)}
      razones={(razones ?? []).filter(r => r.activo).map(r => ({ id: r.id, nombre: r.nombre }))}
      hoy={hoyISOArgentina()}
      nueva={nueva}
    />
  )
}
