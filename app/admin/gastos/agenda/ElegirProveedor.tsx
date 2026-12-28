'use client'

import { useState } from 'react'
import { IconChevronRight } from '@tabler/icons-react'
import Modal from '@/components/ui/Modal'
import SearchInput from '@/components/ui/SearchInput'
import { formatearMonedaExacta } from '@/lib/formato'
import type { Deudor } from '@/lib/gastos/pagos'

const sinTildes = (s: string) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

/** R6: a quién se le paga. Lista entera con buscador, con lo que se le debe a cada uno. */
export default function ElegirProveedor({ open, deudores, haySinProveedor, onCerrar, onElegir }: {
  open: boolean
  deudores: Deudor[]
  /** Hay gastos sin proveedor en la agenda: se avisa dónde se pagan. */
  haySinProveedor: boolean
  onCerrar: () => void
  onElegir: (d: Deudor) => void
}) {
  const [busqueda, setBusqueda] = useState('')
  const palabras = sinTildes(busqueda).split(/\s+/).filter(Boolean)
  const visibles = deudores.filter(d => palabras.every(p => sinTildes(d.proveedor).includes(p)))

  function cerrar() {
    setBusqueda('')
    onCerrar()
  }

  return (
    <Modal open={open} onClose={cerrar} title="Pagar a un proveedor" size="lg" pantallaCompletaMobile>
      <div className="space-y-4">
        <SearchInput value={busqueda} onChange={setBusqueda} placeholder="Buscar proveedor" className="w-full" />
        {visibles.length === 0 ? (
          <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">
            Ningún proveedor con deuda se llama así. Si no le debés nada, no aparece en esta lista.
          </p>
        ) : (
          <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
            {visibles.map(d => (
              <li key={d.proveedorId}>
                <button type="button" onClick={() => { setBusqueda(''); onElegir(d) }}
                  className="flex min-h-14 w-full items-center gap-3 px-4 py-2 text-left hover:bg-surface2 focus-visible:bg-surface2">
                  <span className="min-w-0 flex-1">
                    <span className="block text-sm font-medium text-text [overflow-wrap:anywhere]">{d.proveedor}</span>
                    <span className="block text-xs text-muted">
                      {d.gastos === 1 ? '1 gasto' : `${d.gastos} gastos`}
                      {d.vencido > 0 && <span className="text-brand-red"> · {formatearMonedaExacta(d.vencido)} vencido</span>}
                    </span>
                  </span>
                  <span className="shrink-0 text-sm font-semibold tabular-nums text-text">{formatearMonedaExacta(d.debe)}</span>
                  <IconChevronRight size={16} className="shrink-0 text-muted" aria-hidden />
                </button>
              </li>
            ))}
          </ul>
        )}
        {haySinProveedor && <p className="text-xs text-muted">Los gastos sin proveedor no están acá: se pagan de a uno, desde la agenda.</p>}
      </div>
    </Modal>
  )
}
