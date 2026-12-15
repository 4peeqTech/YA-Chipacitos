'use client'

import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { aplicable, aplicacionesCobro, comprobanteTexto, type FacturaPendiente } from '@/lib/gastos/cuentaCorriente'

/**
 * Qué facturas cancela un cobro. Se proponen todas (las NC primero, después la más
 * vieja) y el importe se reparte solo; destildar una la saca del reparto.
 */
export default function SeleccionFacturas({ facturas: todas, elegidas, onCambiar, importe, cargando }: {
  facturas: FacturaPendiente[]
  elegidas: ReadonlySet<string>
  onCambiar: (s: Set<string>) => void
  importe: number
  cargando?: boolean
}) {
  // Una factura cobrada en los dos lados (pendiente negativo) no se ofrece: se revisa en la ficha.
  const facturas = todas.filter(aplicable)
  const { aplicaciones, aCuenta } = aplicacionesCobro(facturas, elegidas, importe)
  const aplicado = new Map(aplicaciones.map(a => [a.facturaId, a.monto]))

  function alternar(id: string) {
    const s = new Set(elegidas)
    if (s.has(id)) s.delete(id)
    else s.add(id)
    onCambiar(s)
  }

  return (
    <section aria-label="Qué facturas cancela" className="space-y-2">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Qué facturas cancela</p>
        <p className="text-xs text-muted">Primero las NC, después la más vieja.</p>
      </div>
      {cargando ? (
        <p className="text-sm text-muted">Buscando lo que debe…</p>
      ) : facturas.length === 0 ? (
        <p className="text-sm text-muted">No tiene facturas pendientes: el cobro queda a cuenta del cliente.</p>
      ) : (
        <ul className="max-h-72 divide-y divide-border overflow-y-auto rounded-xl border border-border">
          {facturas.map(f => {
            const monto = aplicado.get(f.id) ?? 0
            const nc = f.es_nc
            return (
              <li key={f.id}>
                <label className="flex min-h-11 cursor-pointer items-center gap-3 px-3 py-2 hover:bg-surface2">
                  <input type="checkbox" checked={elegidas.has(f.id)} onChange={() => alternar(f.id)} className="size-5 shrink-0 accent-accent"
                    aria-label={`Elegir ${comprobanteTexto(f)}`} />
                  <span className="min-w-0 flex-1">
                    <span className="block break-words text-sm font-medium text-text">{comprobanteTexto(f)}</span>
                    <span className="block text-xs text-muted">
                      {formatearFecha(f.fecha)} · {nc ? 'a favor' : `debe ${formatearMonedaExacta(f.pendiente)}`}{!nc && f.dias > 30 ? ` · hace ${f.dias} días` : ''}
                    </span>
                  </span>
                  <span className={`shrink-0 text-right text-sm font-semibold tabular-nums ${monto === 0 ? 'text-muted' : nc ? 'text-success' : 'text-text'}`}>
                    {monto === 0 ? '—' : formatearMonedaExacta(monto)}
                  </span>
                </label>
              </li>
            )
          })}
        </ul>
      )}
      {facturas.length > 0 && (
        <p className="text-sm text-muted">
          Queda a cuenta del cliente: <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(aCuenta)}</span>
        </p>
      )}
    </section>
  )
}
