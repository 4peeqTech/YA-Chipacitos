'use client'

import { useEffect, useRef, useState, type ReactNode } from 'react'
import { IconCheck } from '@tabler/icons-react'
import { formatearMonedaExacta } from '@/lib/formato'
import { resumenCancela, textoCancela, type Cancelacion } from '@/lib/gastos/pagos'

/** Un gasto dentro de «Qué cancelás con este pago», con lo que hace falta para reconocerlo. */
export interface RenglonCancela extends Cancelacion {
  nombre: string
  detalle: string
  fecha: string
  local: string
  vence: string
}

/** «28/12», y con el año solo si no es el de hoy: el renglón es angosto. */
function diaMes(iso: string, hoy: string) {
  const [a, m, d] = iso.slice(0, 10).split('-')
  return a === hoy.slice(0, 4) ? `${d}/${m}` : `${d}/${m}/${a}`
}

const A_LA_VISTA = 6
const TONO: Record<Cancelacion['estado'], string> = { pagado: 'text-success', parte: 'text-warning', nada: 'text-muted', nc: 'text-success' }

/** 28-12: qué deudas cancela un pago. El mismo renglón antes de guardar y después (`hecho`). */
export function ListaCancela({ renglones, hoy, hecho = false, entera = false, campo }: {
  renglones: RenglonCancela[]
  hoy: string
  hecho?: boolean
  /** Sin recortar: al elegir a mano cuánto va a cada uno hay que verlos todos. */
  entera?: boolean
  /** En lugar del importe, para elegirlo a mano. */
  campo?: (r: RenglonCancela) => ReactNode
}) {
  const [todos, setTodos] = useState(false)
  const resumen = resumenCancela(renglones, hecho)
  // Recortar para esconder uno solo no ahorra nada.
  const recorta = !entera && !todos && renglones.length > A_LA_VISTA + 1
  return (
    <>
      {resumen && <p aria-live="polite" className="text-sm font-semibold text-text">{resumen}</p>}
      <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
        {(recorta ? renglones.slice(0, A_LA_VISTA) : renglones).map(r => (
          <li key={r.gastoId} className="flex flex-wrap items-start gap-x-3 gap-y-1 px-3 py-2">
            <div className="min-w-0 flex-1 basis-48">
              <p className="line-clamp-2 break-words text-sm font-medium text-text">{r.nombre}</p>
              <p className="text-xs text-muted">
                {[r.detalle, `del ${diaMes(r.fecha, hoy)}`, r.local, r.estado !== 'nc' && `${r.vence < hoy ? 'venció' : 'vence'} el ${diaMes(r.vence, hoy)}`].filter(Boolean).join(' · ')}
              </p>
              <p className={`text-xs font-medium ${TONO[r.estado]}`}>{textoCancela(r, formatearMonedaExacta, hecho)}</p>
            </div>
            {campo && r.estado !== 'nc' ? campo(r) : (
              <p className={`shrink-0 text-sm font-semibold tabular-nums ${r.monto < 0 ? 'text-success' : 'text-text'}`}>
                {r.monto < 0 ? '−' : ''}{formatearMonedaExacta(Math.abs(r.monto))}
              </p>
            )}
          </li>
        ))}
      </ul>
      {recorta && (
        <button type="button" onClick={() => setTodos(true)} className="presionable min-h-11 text-xs font-semibold underline underline-offset-4">
          Ver los {renglones.length}
        </button>
      )}
    </>
  )
}

export interface PagoHecho {
  importe: number
  /** Forma, fecha y cuenta, ya en texto. */
  como: string
  /** Lo que se usó de lo que el proveedor tenía a favor, además del importe. */
  favorUsado: number
  /** Lo que sobró de los cheques y queda a favor del proveedor. */
  quedaAFavor: number
  renglones: RenglonCancela[]
  proveedor: string
  /** Lo que se le sigue debiendo al proveedor; null si desde acá no se sabe. */
  debe: number | null
}

/** Lo que se ve al guardar, en lugar del formulario. */
export function PagoRegistrado({ pago, hoy, onListo }: { pago: PagoHecho; hoy: string; onListo: () => void }) {
  const raiz = useRef<HTMLDivElement>(null)
  // El formulario quedó desplazado hasta el botón: se vuelve arriba y el lector de pantalla lee el resultado.
  useEffect(() => {
    raiz.current?.closest('[role=dialog]')?.scrollTo({ top: 0 })
    raiz.current?.focus({ preventScroll: true })
  }, [])
  return (
    <div ref={raiz} tabIndex={-1} className="space-y-5 outline-none">
      <div className="flex items-center gap-3">
        <span className="flex size-11 shrink-0 items-center justify-center rounded-full bg-green-bg text-success"><IconCheck size={22} aria-hidden /></span>
        <div className="min-w-0">
          <p className="text-xl font-bold tabular-nums text-text">{formatearMonedaExacta(pago.importe)}</p>
          <p className="text-sm text-muted">{pago.como}</p>
        </div>
      </div>
      {pago.favorUsado > 0 && <p className="text-sm text-muted">Más {formatearMonedaExacta(pago.favorUsado)} que el proveedor tenía a favor.</p>}
      {pago.quedaAFavor > 0 && <p className="text-sm font-medium text-success">Quedan {formatearMonedaExacta(pago.quedaAFavor)} a favor del proveedor.</p>}
      <section aria-label="Qué cancelaste" className="space-y-2">
        <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Qué cancelaste</p>
        <ListaCancela renglones={pago.renglones} hoy={hoy} hecho />
        {pago.debe != null && (
          <p className="text-sm text-muted">
            {pago.debe > 0.004
              ? <>A {pago.proveedor} le quedás debiendo <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(pago.debe)}</span>.</>
              : <>A {pago.proveedor} no le quedás debiendo nada.</>}
          </p>
        )}
      </section>
      <div className="sticky -bottom-4 -mx-4 -mb-4 grid border-t border-border bg-surface px-4 pt-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:static sm:mx-0 sm:mb-0 sm:flex sm:justify-end sm:bg-transparent sm:px-0 sm:pb-0">
        <button type="button" onClick={onListo}
          className="presionable min-h-11 rounded-xl bg-accent px-5 text-sm font-semibold text-black hover:opacity-90">Listo</button>
      </div>
    </div>
  )
}
