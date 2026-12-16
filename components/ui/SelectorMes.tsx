'use client'

import { useEffect, useId, useRef, useState, type ReactNode } from 'react'
import { IconChevronDown, IconChevronLeft, IconChevronRight } from '@tabler/icons-react'
import { nombrePeriodo } from '@/lib/gastos/periodos'
import { useCierrePorFondo } from './useCierrePorFondo'

const CORTOS = ['Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun', 'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic']
const mayuscula = (s: string) => s.charAt(0).toUpperCase() + s.slice(1)

/** Suma n meses a un 'YYYY-MM'. */
export function mesMas(mes: string, n: number): string {
  const [a, m] = mes.split('-').map(Number)
  return new Date(Date.UTC(a, m - 1 + n, 1)).toISOString().slice(0, 7)
}

/** Lo que se muestra debajo de cada mes de la grilla (cerrado, con pedido…). */
export interface EstadoMes {
  texto: string
  icono?: ReactNode
  /** Un punto naranja: hay algo para mirar en ese mes. */
  aviso?: boolean
}

/**
 * Elegir un mes: flechas para el anterior y el siguiente, y el nombre del mes
 * abre una grilla del año para ir directo a cualquiera. En el celular la grilla
 * sale desde abajo. Los meses fuera de [min, max] no se pueden elegir.
 */
export default function SelectorMes({
  mes, max, min, onElegir, estados, etiqueta, actual, ocupado = false, leyenda,
}: {
  mes: string
  max: string
  min?: string
  onElegir: (mes: string) => void
  estados?: Record<string, EstadoMes>
  /** Lo que va al lado del nombre (el estado del mes elegido). */
  etiqueta?: ReactNode
  /** El mes de hoy, para «Ir al mes actual». Por defecto, max. */
  actual?: string
  /** Mientras carga el mes elegido. */
  ocupado?: boolean
  /** Explica los estados de la grilla, al pie. */
  leyenda?: ReactNode
}) {
  const [abierto, setAbierto] = useState(false)
  const [anio, setAnio] = useState(() => Number(mes.slice(0, 4)))
  const raiz = useRef<HTMLElement>(null)
  const disparador = useRef<HTMLButtonElement>(null)
  const idPanel = useId()
  const hoy = actual ?? max
  const anterior = mesMas(mes, -1)
  const siguiente = mesMas(mes, 1)
  const fondo = useCierrePorFondo(() => setAbierto(false))
  const anioMin = min ? Number(min.slice(0, 4)) : -Infinity
  const anioMax = Number(max.slice(0, 4))

  useEffect(() => {
    if (!abierto) return
    const tecla = (e: KeyboardEvent) => { if (e.key === 'Escape') { setAbierto(false); disparador.current?.focus() } }
    const afuera = (e: PointerEvent) => {
      // En el celular cierra el fondo; en escritorio, cualquier clic fuera del selector.
      if (raiz.current && !raiz.current.contains(e.target as Node) && window.matchMedia('(min-width: 640px)').matches) setAbierto(false)
    }
    document.addEventListener('keydown', tecla)
    document.addEventListener('pointerdown', afuera)
    return () => { document.removeEventListener('keydown', tecla); document.removeEventListener('pointerdown', afuera) }
  }, [abierto])

  function abrir() {
    setAnio(Number(mes.slice(0, 4)))
    setAbierto(a => !a)
  }
  function elegir(m: string) {
    setAbierto(false)
    // El botón del mes que se tocó desaparece con la grilla: el foco vuelve al selector.
    disparador.current?.focus()
    if (m !== mes) onElegir(m)
  }
  const fuera = (m: string) => m > max || (min != null && m < min)
  const flecha = 'presionable flex size-11 shrink-0 items-center justify-center rounded-xl text-muted hover:bg-surface2 hover:text-text disabled:pointer-events-none disabled:opacity-30'

  const grilla = (
    <div className="space-y-3">
      <div className="flex items-center justify-between">
        <button type="button" onClick={() => setAnio(a => a - 1)} disabled={anio - 1 < anioMin}
          aria-label={`Año anterior: ${anio - 1}`} className={`${flecha} border border-border`}>
          <IconChevronLeft size={18} aria-hidden />
        </button>
        <p className="font-syne text-base font-bold text-text" aria-live="polite">{anio}</p>
        <button type="button" onClick={() => setAnio(a => a + 1)} disabled={anio + 1 > anioMax}
          aria-label={`Año siguiente: ${anio + 1}`} className={`${flecha} border border-border`}>
          <IconChevronRight size={18} aria-hidden />
        </button>
      </div>
      <div className="grid grid-cols-4 gap-1.5">
        {CORTOS.map((corto, i) => {
          const m = `${anio}-${String(i + 1).padStart(2, '0')}`
          const elegido = m === mes
          const e = estados?.[m]
          const sub = e?.texto ?? (m === hoy ? 'actual' : '')
          return (
            <button key={m} type="button" onClick={() => elegir(m)} disabled={fuera(m)}
              aria-label={`${mayuscula(nombrePeriodo(m))}${sub ? `, ${sub}` : ''}`} aria-current={elegido ? 'date' : undefined}
              className={`presionable flex min-h-13 flex-col items-center justify-center gap-0.5 rounded-xl border text-sm font-semibold disabled:pointer-events-none disabled:opacity-30 ${
                elegido ? 'border-accent bg-accent text-black'
                  : m === hoy ? 'border-accent bg-surface text-text hover:bg-surface2'
                  : 'border-border bg-surface text-text hover:border-muted'}`}>
              {corto}
              {sub && (
                <span className={`inline-flex items-center gap-1 text-3xs font-medium ${elegido ? 'text-black/70' : 'text-muted'}`}>
                  {e?.aviso && <span className="size-1.5 rounded-full bg-warning" aria-hidden />}
                  {e?.icono}{sub}
                </span>
              )}
            </button>
          )
        })}
      </div>
      <div className="flex min-h-9 items-center justify-between gap-3 border-t border-border pt-2 text-xs text-muted">
        <span className="min-w-0">{leyenda}</span>
        {mes !== hoy && (
          <button type="button" onClick={() => elegir(hoy)}
            className="presionable min-h-9 shrink-0 font-semibold text-text underline decoration-2 underline-offset-4">
            Ir al mes actual
          </button>
        )}
      </div>
    </div>
  )

  return (
    <nav ref={raiz} aria-label="Mes" className="relative flex items-center gap-1.5 rounded-2xl border border-border bg-surface p-1.5">
      <button type="button" onClick={() => onElegir(anterior)} disabled={fuera(anterior)}
        aria-label={`Mes anterior: ${nombrePeriodo(anterior)}`} className={flecha}>
        <IconChevronLeft size={20} aria-hidden />
      </button>
      <button ref={disparador} type="button" onClick={abrir} aria-expanded={abierto} aria-controls={idPanel} aria-haspopup="dialog"
        className={`presionable flex min-h-11 min-w-0 flex-1 items-center justify-center gap-2 rounded-xl px-2 hover:bg-surface2 ${abierto ? 'bg-surface2' : ''} ${ocupado ? 'opacity-60' : ''}`}>
        <span className="truncate font-syne text-base font-bold text-text sm:text-lg">{mayuscula(nombrePeriodo(mes))}</span>
        {/* En el celular no entra al lado del nombre: el estado ya está en lo que sigue. */}
        {etiqueta && <span className="hidden shrink-0 sm:inline-flex">{etiqueta}</span>}
        <IconChevronDown size={16} className={`shrink-0 text-muted transition-transform ${abierto ? 'rotate-180' : ''}`} aria-hidden />
      </button>
      <button type="button" onClick={() => onElegir(siguiente)} disabled={fuera(siguiente)}
        aria-label={`Mes siguiente: ${nombrePeriodo(siguiente)}`} className={flecha}>
        <IconChevronRight size={20} aria-hidden />
      </button>

      {abierto && (
        <>
          {/* Celular: hoja desde abajo con fondo. */}
          <div className="fixed inset-0 z-50 bg-black/55 sm:hidden" {...fondo} aria-hidden />
          <div id={idPanel} role="dialog" aria-label="Elegir mes"
            className="fixed inset-x-0 bottom-0 z-50 rounded-t-3xl border-t border-border bg-surface2 px-4 pt-3 pb-[max(1.5rem,env(safe-area-inset-bottom))] shadow-modal
                       sm:absolute sm:inset-x-auto sm:bottom-auto sm:left-1/2 sm:top-[calc(100%+8px)] sm:z-40 sm:w-[22rem] sm:-translate-x-1/2 sm:rounded-2xl sm:border sm:p-3">
            <span className="mx-auto mb-3 block h-1 w-10 rounded-full bg-faint sm:hidden" aria-hidden />
            {grilla}
          </div>
        </>
      )}
    </nav>
  )
}
