'use client'

import { startTransition, useTransition } from 'react'
import { IconArrowBackUp } from '@tabler/icons-react'
import { useConfirmar, useToast } from '@/components/ui/ProveedorUI'
import { formatearFechaHora } from '@/lib/formato'
import { describirCambio, type CambioPlan } from '@/lib/gastos/planEditar'
import { deshacerCambio } from './acciones'

/** Cada cambio del plan: quién, cuándo, el antes y el después. Se deshace el último de cada cuenta. */
export default function HistorialPlan({ cambios, nombreDe, onDeshecho }: {
  cambios: CambioPlan[]
  nombreDe: (codigo: string) => string
  onDeshecho?: () => void
}) {
  const toast = useToast()
  const confirmar = useConfirmar()
  const [pendiente, iniciar] = useTransition()

  function deshacer(c: CambioPlan, titulo: string) {
    confirmar({
      titulo: 'Deshacer el cambio',
      mensaje: <>{titulo}. Vuelve a quedar como estaba antes, y esto también queda en el historial.</>,
      textoConfirmar: 'Deshacer',
      onConfirmar: () => iniciar(async () => {
        const r = await deshacerCambio(c.id)
        if (!r.ok) { toast.error(r.error); return }
        startTransition(() => { toast.success('Listo: volvió a quedar como antes'); onDeshecho?.() })
      }),
    })
  }

  return (
    <ul className="divide-y divide-border">
      {cambios.map(c => {
        const { titulo, detalle } = describirCambio(c, nombreDe)
        return (
          <li key={c.id} className="flex flex-wrap items-start justify-between gap-x-3 gap-y-1 px-4 py-3">
            <div className="min-w-0 flex-1 basis-56 space-y-0.5">
              <p className="text-sm font-medium text-text [overflow-wrap:anywhere]">{titulo}</p>
              {detalle.map(d => <p key={d} className="text-sm text-muted [overflow-wrap:anywhere]">{d}</p>)}
              <p className="text-xs text-muted">{c.persona ?? 'Sistema'} · {formatearFechaHora(c.en)}</p>
            </div>
            {c.se_deshace && (
              <button type="button" disabled={pendiente} onClick={() => deshacer(c, titulo)}
                className="presionable inline-flex min-h-11 items-center gap-1.5 rounded-xl border border-border px-3 text-sm font-medium text-text hover:bg-surface2 disabled:opacity-50">
                <IconArrowBackUp size={16} aria-hidden /> Deshacer
              </button>
            )}
          </li>
        )
      })}
    </ul>
  )
}
