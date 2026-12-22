'use client'

import { useMemo, useState } from 'react'
import { History, Loader2 } from 'lucide-react'
import { createClientTipado } from '@/lib/supabase/client'
import { formatearFechaHora } from '@/lib/formato'

type Json = string | number | boolean | null | Json[] | { [k: string]: Json }

interface Fila {
  id: number
  accion: string
  antes: Json
  despues: Json
  motivo: string | null
  usuario: string | null
  en: string
}

const ACCION: Record<string, string> = {
  alta: 'Alta',
  edicion: 'Cambios',
  anulacion: 'Anulación',
  estado: 'Cambio de estado',
  baja: 'Baja',
}

function valor(v: Json | undefined): string {
  if (v == null || v === '') return '—'
  if (typeof v === 'boolean') return v ? 'Sí' : 'No'
  if (Array.isArray(v)) return v.map(x => valor(x)).join(' / ')
  if (typeof v === 'object') return JSON.stringify(v)
  return String(v)
}

/**
 * Historial de un registro (tabla historial_cambios, que llenan los triggers).
 * Plegado: lee la base recién al abrirlo. `etiquetas` traduce las columnas a lo
 * que dice la pantalla; las que no están se muestran con su nombre. `valores`
 * traduce el valor de una columna (un id a su nombre, una clave a su texto).
 */
export default function HistorialCambios({ tabla, registroId, etiquetas = {}, valores = {}, campos, sinUsuario = 'Sistema' }: {
  tabla: string
  registroId: string
  etiquetas?: Record<string, string>
  valores?: Record<string, (v: string) => string>
  /** Si viene, solo se muestran estas columnas; un cambio que no toca ninguna no aparece. */
  campos?: string[]
  /** Cómo se nombra un cambio sin usuario (lo hizo una sincronización o el sistema). */
  sinUsuario?: string
}) {
  const supabase = useMemo(() => createClientTipado(), [])
  const [filas, setFilas] = useState<Fila[] | null>(null)
  const [nombres, setNombres] = useState<Record<string, string>>({})
  const [error, setError] = useState('')

  async function cargar() {
    if (filas) return
    const { data, error: e } = await supabase
      .from('historial_cambios')
      .select('id, accion, antes, despues, motivo, usuario, en')
      .eq('tabla', tabla)
      .eq('registro_id', registroId)
      .order('en', { ascending: false })
      .limit(50)
    if (e) { setError('No pudimos traer el historial.'); return }
    const lista = ((data ?? []) as Fila[]).filter(f => !campos || f.accion !== 'edicion'
      || Object.keys((f.despues ?? {}) as Record<string, Json>).some(k => campos.includes(k)))
    const ids = [...new Set(lista.map(f => f.usuario).filter((x): x is string => !!x))]
    if (ids.length) {
      const { data: perfiles } = await supabase.from('profiles').select('id, nombre').in('id', ids)
      setNombres(Object.fromEntries((perfiles ?? []).map(p => [p.id, p.nombre])))
    }
    setFilas(lista)
  }

  const nombreCampo = (k: string) => etiquetas[k] ?? k.replace(/_/g, ' ')
  const mostrar = (k: string, v: Json | undefined) =>
    ((typeof v === 'string' && v) || typeof v === 'number') && valores[k] ? valores[k](String(v)) : valor(v)

  return (
    <details className="group rounded-xl border border-border" onToggle={e => { if ((e.target as HTMLDetailsElement).open) cargar() }}>
      <summary className="presionable flex min-h-11 cursor-pointer list-none items-center gap-2 px-3 text-sm font-semibold text-text">
        <History size={15} className="text-muted" aria-hidden /> Historial de cambios
      </summary>
      <div className="border-t border-border px-3 py-2 text-sm">
        {error && <p className="text-brand-red">{error}</p>}
        {!error && !filas && <p className="flex items-center gap-2 text-muted"><Loader2 size={14} className="animate-spin" aria-hidden /> Cargando…</p>}
        {filas && filas.length === 0 && <p className="text-muted">Todavía no hay cambios registrados.</p>}
        {filas && filas.length > 0 && (
          <ol className="divide-y divide-border">
            {filas.map(f => {
              const despues = (f.despues ?? {}) as Record<string, Json>
              const antes = (f.antes ?? {}) as Record<string, Json>
              const claves = f.accion === 'alta' || f.accion === 'baja' ? []
                : Object.keys(despues).filter(k => !campos || campos.includes(k))
              return (
                <li key={f.id} className="space-y-1 py-2">
                  <p className="flex flex-wrap items-baseline gap-x-2 text-xs text-muted">
                    <span className="font-semibold text-text">{ACCION[f.accion] ?? f.accion}</span>
                    <span>{formatearFechaHora(f.en)}</span>
                    <span>{f.usuario ? nombres[f.usuario] ?? 'Usuario' : sinUsuario}</span>
                  </p>
                  {claves.length > 0 && (
                    <ul className="space-y-0.5 text-xs">
                      {claves.map(k => (
                        <li key={k} className="break-words">
                          <span className="text-muted">{nombreCampo(k)}:</span>{' '}
                          <span className="text-faint line-through">{mostrar(k, antes[k])}</span>{' → '}
                          <span className="text-text">{mostrar(k, despues[k])}</span>
                        </li>
                      ))}
                    </ul>
                  )}
                  {f.motivo && <p className="text-xs text-text">Motivo: {f.motivo}</p>}
                </li>
              )
            })}
          </ol>
        )}
      </div>
    </details>
  )
}
