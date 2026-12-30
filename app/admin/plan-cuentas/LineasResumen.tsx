'use client'

import { startTransition, useMemo, useTransition } from 'react'
import { SegmentedControl } from '@/components/ui/Chip'
import { useConfirmar, useToast } from '@/components/ui/ProveedorUI'
import type { CuentaPlan } from '@/lib/gastos/plan'
import {
  ETIQUETA_COMPORTAMIENTO, NOMBRE_TABLERO, lineaCambiable, nombreLinea,
  type Comportamiento, type LineaResumen, type TableroPlan,
} from '@/lib/gastos/planEditar'
import { guardarLinea } from './acciones'

const OPCIONES = (['variable', 'fijo', 'fuera'] as const).map(value => ({ value, label: ETIQUETA_COMPORTAMIENTO[value] }))

const TABLEROS: { id: TableroPlan; titulo: string }[] = [
  { id: 'locales', titulo: 'Locales y churrería' },
  { id: 'fabrica', titulo: 'Fábrica, depósito y administración' },
]

/** Si cada línea del Resumen por local es variable, fija o queda afuera del resultado. */
export default function LineasResumen({ lineas, plan }: { lineas: LineaResumen[]; plan: CuentaPlan[] }) {
  const toast = useToast()
  const confirmar = useConfirmar()
  const [pendiente, iniciar] = useTransition()

  const cuantas = useMemo(() => {
    const n = new Map<string, number>()
    for (const c of plan) {
      if (!c.imputable) continue
      for (const k of [`locales|${c.tableroLocales}`, `fabrica|${c.tableroFabrica}`]) n.set(k, (n.get(k) ?? 0) + 1)
    }
    return n
  }, [plan])

  function cambiar(l: LineaResumen, tablero: TableroPlan, a: Comportamiento) {
    if (a === l.comportamiento || pendiente) return
    const nombre = nombreLinea(l.agrupacion)
    confirmar({
      titulo: `«${nombre}» pasa a ${ETIQUETA_COMPORTAMIENTO[a].toLowerCase()}`,
      mensaje: <>Cambia el Resumen de {NOMBRE_TABLERO[tablero]} en todos los meses, también en los cerrados. Los gastos no se tocan.</>,
      textoConfirmar: 'Cambiar',
      onConfirmar: () => iniciar(async () => {
        const r = await guardarLinea(tablero, l.agrupacion, a, l.comportamiento)
        if (!r.ok) { toast.error(r.error); return }
        startTransition(() => { toast.success(`Listo: «${nombre}» ahora es ${a === 'fuera' ? 'una línea que queda afuera' : `gasto ${a}`}`) })
      }),
    })
  }

  return (
    <div className="space-y-6">
      <p className="max-w-prose text-sm text-muted">
        Lo variable se resta primero de las ventas y da la contribución; lo fijo se resta después y da el resultado. Lo que queda afuera no se resta.
      </p>
      {TABLEROS.map(t => (
        <section key={t.id} className="space-y-2" aria-labelledby={`lineas-${t.id}`}>
          <h2 id={`lineas-${t.id}`} className="font-semibold text-text">{t.titulo}</h2>
          <ul className="divide-y divide-border overflow-hidden rounded-2xl border border-border bg-surface">
            {lineas.filter(l => l.tablero === t.id && lineaCambiable(l.agrupacion)).map(l => {
              const n = cuantas.get(`${t.id}|${l.agrupacion}`) ?? 0
              return (
                <li key={l.agrupacion} className="flex flex-wrap items-center justify-between gap-x-4 gap-y-2 px-4 py-3">
                  <div className="min-w-0">
                    <p className="font-medium text-text">{nombreLinea(l.agrupacion)}</p>
                    <p className="text-xs text-muted">{n === 1 ? '1 cuenta' : `${n} cuentas`}</p>
                  </div>
                  <div role="group" aria-label={`Cómo suma ${nombreLinea(l.agrupacion)}`}>
                    <SegmentedControl opciones={OPCIONES} value={l.comportamiento as Comportamiento} onChange={a => cambiar(l, t.id, a)} />
                  </div>
                </li>
              )
            })}
          </ul>
        </section>
      ))}
    </div>
  )
}
