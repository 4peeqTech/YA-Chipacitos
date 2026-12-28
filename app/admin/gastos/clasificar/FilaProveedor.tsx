'use client'

import { useState, useTransition } from 'react'
import { IconLink } from '@tabler/icons-react'
import { Puntos } from '@/components/ui/Cargando'
import { useToast } from '@/components/ui/ProveedorUI'
import { formatearMonedaExacta } from '@/lib/formato'
import type { NombreFudo } from '@/lib/gastos/nombresFudo'
import type { ProveedorGasto } from '@/lib/gastos/modelo'
import type { CuentaPlan } from '@/lib/gastos/plan'
import { guardarProveedorFudo } from '../acciones'
import { CampoProveedor } from '../CamposCarga'

const botonSecundario = 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50'
const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`

/** Un nombre que viene de Fudo y su proveedor. La usan Clasificar Fudo › Proveedores y Proveedores › Vincular Fudo. */
export default function FilaProveedor({ n, proveedores, cuentas }: { n: NombreFudo; proveedores: ProveedorGasto[]; cuentas: CuentaPlan[] }) {
  const toast = useToast()
  const [guardando, startTransition] = useTransition()
  // Optimista: muestra lo elegido mientras se guarda.
  const [elegido, setElegido] = useState({ id: n.proveedor_id ?? '', noEs: n.no_es_proveedor })
  const impagos = Number(n.impagos)
  const locales = (n.locales ?? []).map(l => l.replace(/^YA! /, '')).join(', ')
  const sinVincular = !elegido.id && !elegido.noEs

  function guardar(id: string, noEs: boolean, nombre: string) {
    if (id === elegido.id && noEs === elegido.noEs) return
    const antes = elegido
    setElegido({ id, noEs })
    startTransition(async () => {
      const r = await guardarProveedorFudo({ texto: n.texto, proveedorId: id || null, noEsProveedor: noEs })
      if (!r.ok) { setElegido(antes); toast.error(r.error); return }
      toast.success(id
        ? `Listo: ${plural(r.data, 'gasto queda', 'gastos quedan')} a nombre de ${nombre}. Los que vengan de Fudo, también.`
        : noEs ? `Listo: ${n.texto} no es un proveedor. Sus gastos se pagan de a uno.`
        : `${n.texto} quedó sin vincular.`,
        { label: 'Deshacer', clave: `fudo:${n.etiqueta}`, onClick: () => deshacer(antes, { id, noEs }) })
    })
  }

  // Vuelve a lo que había antes del último cambio. En Vincular Fudo la fila ya puede estar en la otra lista:
  // la acción anda igual y la página se actualiza sola.
  function deshacer(antes: typeof elegido, despues: typeof elegido) {
    setElegido(antes)
    startTransition(async () => {
      const r = await guardarProveedorFudo({ texto: n.texto, proveedorId: antes.id || null, noEsProveedor: antes.noEs })
      if (!r.ok) { setElegido(despues); toast.error(r.error); return }
      const anterior = proveedores.find(p => p.id === antes.id)?.nombre
      toast.success(antes.id ? `Deshecho: ${n.texto} vuelve a ${anterior ?? 'su proveedor anterior'}.`
        : antes.noEs ? `Deshecho: ${n.texto} vuelve a «No es un proveedor».`
        : `Deshecho: ${n.texto} vuelve a estar sin vincular.`)
    })
  }

  return (
    <li className="grid gap-3 px-4 py-4 md:grid-cols-2 md:items-start">
      <div className="min-w-0 space-y-1">
        <p className="break-words font-medium text-text">{n.texto}</p>
        <p className="text-xs text-muted">
          {plural(Number(n.gastos), 'gasto', 'gastos')} · <span className="tabular-nums">{formatearMonedaExacta(Number(n.monto ?? 0))}</span>
          {locales && <> · {locales}</>}
        </p>
        <p className="flex flex-wrap gap-x-3 gap-y-1 text-xs">
          {sinVincular && <span className="font-semibold text-warning">Sin vincular</span>}
          {impagos > 0 && <span className="text-muted">{plural(impagos, 'sin pagar', 'sin pagar')}</span>}
        </p>
      </div>
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1 space-y-1">
          {sinVincular && n.sugerido_id && (
            <button type="button" disabled={guardando} className={`${botonSecundario} w-full`}
              onClick={() => guardar(n.sugerido_id, false, n.sugerido_nombre)}>
              <IconLink size={16} aria-hidden /> Vincular con {n.sugerido_nombre}
            </button>
          )}
          <CampoProveedor
            proveedores={proveedores}
            value={elegido.id}
            proveedorActual={n.proveedor_id ?? ''}
            onElegir={p => guardar(p?.id ?? '', false, p?.nombre ?? '')}
            sinProveedor={false}
            motivo=""
            onSinProveedor={() => {}}
            onMotivo={() => {}}
            cuentas={cuentas}
            invalido={false}
            disabled={guardando || elegido.noEs}
            permitirSinProveedor={false}
            nombreInicial={n.texto}
          />
          <label className="flex min-h-11 cursor-pointer items-center gap-2 text-sm text-text">
            <input type="checkbox" className="size-4 accent-accent" checked={elegido.noEs} disabled={guardando}
              onChange={e => guardar('', e.target.checked, '')} />
            No es un proveedor
          </label>
        </div>
        {guardando && <span className="mt-3"><Puntos /></span>}
      </div>
    </li>
  )
}
