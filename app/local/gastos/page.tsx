import { IconLock } from '@tabler/icons-react'
import { cargarAcceso, sucursalesDeLocales } from '@/lib/permisos/servidor'
import { puede } from '@/lib/permisos/acceso'
import { hoyISOArgentina } from '@/lib/fechas'
import EmptyState from '@/components/ui/EmptyState'
import { consultarCuentasGastos } from '@/app/admin/gastos/datos'
import GastosLocalClient, { type GastoLocal } from './GastosLocalClient'

export const metadata = {
  title: 'Gastos del local | YA! Chipacitos',
  description: 'Los gastos del local: cargalos con su ticket y su tipo de gasto; Administración los revisa.',
}

export default async function GastosLocalPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const { supabase, acceso } = await cargarAcceso()
  const { actual } = await sucursalesDeLocales()
  if (!acceso || !actual) return null
  if (!acceso.esAdmin && !puede(acceso, 'gastos.cargar_local')) {
    return (
      <div className="p-4">
        <EmptyState icono={IconLock} titulo="No podés cargar gastos"
          descripcion="Cargar los gastos en efectivo es para los locales que no usan Fudo. Si te hace falta, pedíselo a quien gestiona usuarios." />
      </div>
    )
  }

  const params = await searchParams
  const hoy = hoyISOArgentina()
  const mesHoy = hoy.slice(0, 7)
  const pedido = typeof params.mes === 'string' && /^\d{4}-(0[1-9]|1[0-2])$/.test(params.mes) ? params.mes : mesHoy
  const mes = pedido > mesHoy ? mesHoy : pedido
  const [{ data, error }, cuentas] = await Promise.all([
    supabase.rpc('gastos_local_listar', { p_local: actual.nombre, p_mes: mes }),
    // 22-12: el local elige la cuenta como Ceci (solo las de gasto: no compras internas ni retiros).
    consultarCuentasGastos(supabase).then(cs => cs.filter(c => c.usoGastos === 'gasto')),
  ])

  return (
    <GastosLocalClient
      local={actual.nombre}
      mes={mes}
      mesHoy={mesHoy}
      hoy={hoy}
      cuentas={cuentas}
      gastos={((data ?? []) as GastoLocal[]).map(g => ({ ...g, monto: Number(g.monto) }))}
      errorCarga={error ? 'No pudimos traer los gastos. Recargá la página.' : null}
    />
  )
}
