'use client'

import { useEffect } from 'react'
import { useRouter } from 'next/navigation'
import { IconAlertTriangle, IconChevronDown, IconCircleCheck, IconLink } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import EmptyState from '@/components/ui/EmptyState'
import FilaProveedor from '@/app/admin/gastos/clasificar/FilaProveedor'
import { faltaVincular, type NombreFudo } from '@/lib/gastos/nombresFudo'
import type { ProveedorGasto } from '@/lib/gastos/modelo'
import type { CuentaPlan } from '@/lib/gastos/plan'

const lista = 'divide-y divide-border rounded-2xl border border-border bg-surface'

export default function VincularFudoClient({ nombres, proveedores, cuentas, error }: {
  nombres: NombreFudo[]
  proveedores: ProveedorGasto[]
  cuentas: CuentaPlan[]
  error: boolean
}) {
  // Next no vuelve a armar el layout al cambiar de pestaña: sin esto, el número de la pestaña queda viejo
  // si Fudo trajo nombres nuevos desde que se abrió Proveedores.
  const router = useRouter()
  useEffect(() => { router.refresh() }, [router])

  const pendientes = nombres.filter(faltaVincular)
  const resueltos = nombres.filter(n => !faltaVincular(n))

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconLink}
        titulo="Vincular proveedores de Fudo"
        descripcion="Los nombres que llegaron de Fudo y no coinciden con ningún proveedor. Elegí cuál es, dalo de alta o marcá que no es un proveedor. Se hace una sola vez."
      />

      {error ? (
        <p className="flex items-start gap-2 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning">
          <IconAlertTriangle size={16} className="mt-0.5 shrink-0" aria-hidden />
          No pudimos traer los nombres de Fudo. Recargá la página; si sigue pasando, avisanos.
        </p>
      ) : (
        <>
          {pendientes.length === 0 ? (
            <div className="overflow-hidden rounded-2xl border border-border">
              <EmptyState icono={IconCircleCheck} titulo="No hay nombres por vincular" descripcion="Cuando llegue de Fudo un proveedor que el sistema no conoce, aparece acá." />
            </div>
          ) : (
            <section aria-labelledby="por-vincular" className="space-y-2">
              <h2 id="por-vincular" className="text-sm font-semibold text-text">Por vincular ({pendientes.length})</h2>
              <ul className={lista}>
                {pendientes.map(n => <FilaProveedor key={n.etiqueta} n={n} proveedores={proveedores} cuentas={cuentas} />)}
              </ul>
            </section>
          )}

          {resueltos.length > 0 && (
            <details className="group space-y-2">
              <summary className="presionable flex min-h-11 cursor-pointer list-none items-center gap-2 text-sm font-semibold text-text [&::-webkit-details-marker]:hidden">
                <IconChevronDown size={16} className="shrink-0 transition-transform group-open:rotate-180" aria-hidden />
                Ya resueltos ({resueltos.length})
              </summary>
              <ul className={lista}>
                {resueltos.map(n => <FilaProveedor key={n.etiqueta} n={n} proveedores={proveedores} cuentas={cuentas} />)}
              </ul>
            </details>
          )}
        </>
      )}
    </div>
  )
}
