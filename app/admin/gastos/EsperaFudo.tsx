'use client'

import { useState, useTransition } from 'react'
import Link from 'next/link'
import { IconLock } from '@tabler/icons-react'
import { controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { mesPropuesto, mesesParaElegir, nombrePeriodo } from '@/lib/gastos/periodos'
import type { GastoVista } from '@/lib/gastos/modelo'
import { resolverEspera } from './acciones'
import { useMesesCerrados } from './AvisoMesCerrado'

/**
 * G9: un gasto de Fudo de un mes cerrado. «Gasto»: no suma hasta que se elige
 * a qué mes va (el suyo, reabriéndolo, o uno abierto). «Cambio»: Fudo cambió un
 * gasto de un mes cerrado; se aplica solo cuando se reabre ese mes.
 */
export default function EsperaFudo({ gasto, hoy, ocupado, onListo }: {
  gasto: GastoVista
  hoy: string
  ocupado: boolean
  onListo: () => void
}) {
  const toast = useToast()
  const cerrados = useMesesCerrados()
  const [pendiente, startTransition] = useTransition()
  const espera = gasto.espera
  const [elegido, setElegido] = useState<string | null>(null)
  if (!espera) return null

  if (espera.tipo === 'cambio') {
    // El mes cerrado puede ser el del gasto o el de la fecha nueva que manda Fudo.
    const mesCerrado = cerrados.includes(espera.mesGasto) ? espera.mesGasto : espera.mesFudo
    return (
      <div role="status" className="space-y-1 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm text-warning">
        <p className="flex items-center gap-2 font-semibold"><IconLock size={16} aria-hidden /> Cambio de Fudo en espera</p>
        <p>
          Fudo cambió este gasto (monto, fecha, un pago o lo canceló), pero {nombrePeriodo(mesCerrado)} está cerrado: el gasto sigue como estaba.
          El cambio se aplica solo en la próxima actualización de Fudo después de{' '}
          <Link href={`/admin/gastos/meses?mes=${mesCerrado}`} className="font-semibold underline decoration-2 underline-offset-4">reabrir el mes</Link>.
        </p>
      </div>
    )
  }

  const mes = nombrePeriodo(espera.mesFudo)
  const opciones = mesesParaElegir(hoy, espera.mesFudo, cerrados)
  const valor = elegido ?? (mesPropuesto(hoy, espera.mesFudo, cerrados) || espera.mesFudo)
  const elegidoCerrado = opciones.find(o => o.periodo === valor)?.cerrado ?? cerrados.includes(valor)

  function mandar() {
    if (elegidoCerrado) return
    startTransition(async () => {
      const r = await resolverEspera(gasto.id, valor)
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`Gasto pasado a ${nombrePeriodo(valor)}`)
      onListo()
    })
  }

  return (
    <div className="space-y-3 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm">
      <p className="flex items-center gap-2 font-semibold text-warning"><IconLock size={16} aria-hidden /> En espera: elegí a qué mes va</p>
      <p className="text-text">
        Fudo lo trajo con fecha de {mes}, que está cerrado. Hasta que elijas el mes no suma en ningún total, no aparece en la agenda y no se puede pagar.
        Va a su mes o a uno posterior: si lo mandás a otro, la fecha pasa al día 1 de ese mes y la de Fudo queda en las observaciones.
      </p>
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center">
        <select className={`${controlClass} min-h-11 w-full sm:w-64`} value={valor} onChange={e => setElegido(e.target.value)} aria-label="Mes al que va el gasto">
          {opciones.map(o => (
            <option key={o.periodo} value={o.periodo}>
              {nombrePeriodo(o.periodo)}{o.cerrado ? ' (cerrado)' : ''}{o.periodo === espera.mesFudo ? ' · el de Fudo' : ''}
            </option>
          ))}
        </select>
        <button type="button" onClick={mandar} disabled={pendiente || ocupado || elegidoCerrado}
          className="presionable min-h-11 rounded-xl bg-accent px-4 text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
          {pendiente ? 'Pasando…' : `Pasar a ${nombrePeriodo(valor)}`}
        </button>
      </div>
      {elegidoCerrado && (
        <p className="text-warning">
          {nombrePeriodo(valor).replace(/^./, c => c.toUpperCase())} está cerrado. Para dejarlo en su mes,{' '}
          <Link href={`/admin/gastos/meses?mes=${valor}`} className="font-semibold underline decoration-2 underline-offset-4">reabrilo</Link> y volvé a elegirlo.
        </p>
      )}
    </div>
  )
}
