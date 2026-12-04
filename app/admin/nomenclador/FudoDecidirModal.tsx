'use client'

import { useState, useTransition } from 'react'
import { IconInfoCircle } from '@tabler/icons-react'
import Modal from '@/components/ui/Modal'
import { Field } from '@/components/ui/Field'
import ListaBuscable from '@/components/ui/ListaBuscable'
import { useToast } from '@/components/ui/ProveedorUI'
import type { FudoFila, ItemNom } from '@/lib/nomenclador/tipos'
import { botonPrimario, botonSecundario, opcionesItems } from './comun'
import { decidirFudo } from './acciones'
import type { GrupoFudo } from './FudoPanel'

// Vincular (o cambiar el vínculo) o marcar «No se controla» una fila de la
// pestaña Fudo, eligiendo en qué locales. Canvas: pantalla «Vincular».
export default function FudoDecidirModal({ grupo, modo, items, mismoIdEnOtros, onCerrar }: {
  grupo: GrupoFudo
  modo: 'vinculado' | 'no_controla'
  items: ItemNom[]
  /** Productos con el mismo ID pero otro nombre (en otros locales): no se tocan. */
  mismoIdEnOtros: FudoFila[]
  onCerrar: () => void
}) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const sugerido = grupo.sugerencia?.estado === 'vinculado' ? grupo.sugerencia.item_id : null
  const [itemId, setItemId] = useState(grupo.itemId ?? sugerido ?? '')
  const [locales, setLocales] = useState(() => new Set(grupo.filas.map(f => f.local)))

  // Los otros productos con este ID, agrupados por nombre: «En A y B el ID 102 es «X»».
  const otros = new Map<string, string[]>()
  for (const f of mismoIdEnOtros) otros.set(f.nombre, [...(otros.get(f.nombre) ?? []), f.local])

  function alternar(local: string) {
    setLocales(s => {
      const n = new Set(s)
      if (n.has(local)) n.delete(local)
      else n.add(local)
      return n
    })
  }

  function guardar() {
    if (modo === 'vinculado' && !itemId) { toast.error('Elegí el ítem del nomenclador.'); return }
    const filas = grupo.filas.filter(f => locales.has(f.local)).map(f => ({ local: f.local, fudoId: f.fudo_id }))
    startTransition(async () => {
      const r = await decidirFudo({ filas, estado: modo, itemId: modo === 'vinculado' ? itemId : null })
      if (!r.ok) { toast.error(r.error); return }
      toast.success(modo === 'vinculado'
        ? `Vinculado en ${r.data} ${r.data === 1 ? 'local' : 'locales'}.`
        : `No se controla en ${r.data} ${r.data === 1 ? 'local' : 'locales'}.`)
      onCerrar()
    })
  }

  const n = locales.size
  const titulo = modo === 'vinculado'
    ? `${grupo.estado === 'vinculado' ? 'Cambiar' : 'Vincular'} «${grupo.nombre}»`
    : `«${grupo.nombre}» no se controla`

  return (
    <Modal open onClose={onCerrar} size="lg" title={titulo}>
      <div className="space-y-4">
        {modo === 'vinculado' ? (
          <Field label="Ítem del nomenclador" obligatorio
            ayuda={sugerido && itemId === sugerido && grupo.sugerencia ? `Sugerido: ${grupo.sugerencia.motivo}` : undefined}>
            <ListaBuscable value={itemId} onChange={setItemId} aria-label="Ítem del nomenclador" placeholder="Buscá por nombre o código…"
              opciones={opcionesItems(items)} />
          </Field>
        ) : (
          <p className="text-sm text-muted">
            Queda decidido que este producto no se sigue desde el sistema (por ejemplo, cafés o bebidas) y deja de aparecer en Nuevos. Se puede deshacer.
          </p>
        )}

        <fieldset className="space-y-2">
          <legend className="mb-1 text-sm font-medium">En qué locales <span className="font-normal text-muted">(mismo ID y mismo nombre)</span></legend>
          {grupo.filas.map(f => (
            <label key={f.local} className="flex min-h-11 items-center gap-3 rounded-lg px-1 sm:min-h-9">
              <input type="checkbox" checked={locales.has(f.local)} onChange={() => alternar(f.local)} className="size-4 accent-[var(--color-accent)]" />
              <span className="text-sm">{f.local}</span>
              <span className="font-mono text-xs text-muted">ID {f.fudo_id}</span>
            </label>
          ))}
        </fieldset>

        {otros.size > 0 && (
          <div className="flex gap-2.5 rounded-xl bg-info-bg p-3 text-sm">
            <IconInfoCircle size={18} className="mt-0.5 shrink-0 text-info" />
            <div className="space-y-1">
              {[...otros].map(([nombre, ls]) => (
                <p key={nombre}>
                  En {ls.join(', ')} el ID {grupo.fudoId} es «{nombre}»: es otro producto y no se toca.
                </p>
              ))}
            </div>
          </div>
        )}

        <div className="flex flex-col-reverse gap-2 border-t border-border pt-4 sm:flex-row sm:justify-end">
          <button type="button" onClick={onCerrar} className={botonSecundario}>Cancelar</button>
          <button type="button" onClick={guardar} disabled={pendiente || n === 0} className={botonPrimario}>
            {modo === 'vinculado'
              ? `Vincular en ${n} ${n === 1 ? 'local' : 'locales'}`
              : `No se controla en ${n} ${n === 1 ? 'local' : 'locales'}`}
          </button>
        </div>
      </div>
    </Modal>
  )
}
