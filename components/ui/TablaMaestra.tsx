'use client'

import { useEffect, useState } from 'react'
import { Pencil, Plus, Search, Trash2 } from 'lucide-react'
import Modal from './Modal'
import InputNumero from './InputNumero'
import HelpTooltip from './HelpTooltip'
import { controlClass } from './Field'
import { useToasts, ToastStack } from './Toast'

interface Item { id: string; nombre: string; activo: boolean; [key: string]: unknown }

interface CampoExtraBase {
  key: string
  label: string
  /** Solo se muestra si el checkbox con esta key está en `true`. */
  dependeDe?: string
}
export type CampoExtra =
  | (CampoExtraBase & { tipo: 'numero'; step?: string; obligatorio?: boolean })
  | (CampoExtraBase & { tipo: 'checkbox'; ayuda?: string; /** El valor guardado/leído es `!checked`. */ invertido?: boolean; /** Valor guardado al crear (por defecto true). */ porDefecto?: boolean })
  | (CampoExtraBase & { tipo: 'select'; opciones: { valor: string; label: string }[] })
  | (CampoExtraBase & { tipo: 'texto'; placeholder?: string; inputMode?: 'text' | 'numeric' })

interface Props {
  titulo: string
  descripcion: string
  apiPath: string
  /** Forma singular de `titulo`, para textos como "Nuevo sabor" / "Editar sabor". */
  singular?: string
  camposExtra?: CampoExtra[]
  /** Badges/subtítulo por fila, para no meter lógica de dominio dentro de la tabla. */
  resumenFila?: (item: Item) => React.ReactNode
  /** Después de crear, editar, activar o eliminar (otra parte de la pantalla usa la misma lista). */
  onCambio?: () => void
}

type ModalTipo = 'crear' | 'editar' | null

function valorDefault(campo: CampoExtra): unknown {
  if (campo.tipo === 'checkbox') return campo.porDefecto ?? true
  if (campo.tipo === 'select') return campo.opciones[0]?.valor ?? ''
  if (campo.tipo === 'texto') return ''
  return ''
}

export default function TablaMaestra({ titulo, descripcion, apiPath, singular, camposExtra, resumenFila, onCambio }: Props) {
  const nombreSingular = singular ?? titulo.toLowerCase()
  const [items, setItems] = useState<Item[]>([])
  const [loading, setLoading] = useState(true)
  const [busqueda, setBusqueda] = useState('')
  const [modal, setModal] = useState<ModalTipo>(null)
  const [itemActual, setItemActual] = useState<Item | null>(null)
  const [formNombre, setFormNombre] = useState('')
  const [formExtras, setFormExtras] = useState<Record<string, unknown>>({})
  const [eliminando, setEliminando] = useState<Item | null>(null)
  const [guardando, setGuardando] = useState(false)
  const toast = useToasts()

  const [errorCarga, setErrorCarga] = useState('')
  const cargar = () => {
    setLoading(true)
    fetch(apiPath)
      .then(r => r.json())
      .then(d => {
        setItems(Array.isArray(d) ? d : [])
        // Sin permiso (403) o error de la API: se dice, no se muestra una lista vacía.
        setErrorCarga(Array.isArray(d) ? '' : typeof d?.error === 'string' ? d.error : 'No se pudo cargar la lista.')
      })
      .catch(() => toast.error('No se pudo cargar la lista'))
      .finally(() => setLoading(false))
  }
  // eslint-disable-next-line react-hooks/exhaustive-deps
  useEffect(() => { cargar() }, [apiPath])

  const filtrados = items.filter(i => i.nombre.toLowerCase().includes(busqueda.toLowerCase()))

  function abrirCrear() {
    setFormNombre('')
    setFormExtras(Object.fromEntries((camposExtra ?? []).map(c => [c.key, valorDefault(c)])))
    setItemActual(null)
    setModal('crear')
  }

  function abrirEditar(item: Item) {
    setFormNombre(item.nombre)
    setFormExtras(Object.fromEntries((camposExtra ?? []).map(c => [c.key, item[c.key] ?? valorDefault(c)])))
    setItemActual(item)
    setModal('editar')
  }

  function cerrarModal() {
    setModal(null); setItemActual(null)
  }

  /** Valor mostrado (post-inversión) de un checkbox de camposExtra, para resolver dependeDe. */
  function checkboxMarcado(key: string): boolean {
    const campo = (camposExtra ?? []).find(c => c.key === key)
    const valor = !!formExtras[key]
    return campo?.tipo === 'checkbox' && campo.invertido ? !valor : valor
  }

  /** Campos numéricos obligatorios visibles (respetando dependeDe) sin completar. */
  const numerosFaltantes = (camposExtra ?? []).filter(c =>
    c.tipo === 'numero' && c.obligatorio &&
    (!c.dependeDe || checkboxMarcado(c.dependeDe)) &&
    String(formExtras[c.key] ?? '').trim() === ''
  )

  async function guardar() {
    if (!formNombre.trim()) { toast.error('El nombre es obligatorio'); return }
    if (numerosFaltantes.length > 0) { toast.error(`${numerosFaltantes[0].label} es obligatorio`); return }

    setGuardando(true)
    const body: Record<string, unknown> = { nombre: formNombre.trim() }
    for (const c of camposExtra ?? []) {
      body[c.key] = c.tipo === 'numero' ? Number(formExtras[c.key])
        : c.tipo === 'texto' ? String(formExtras[c.key] ?? '').trim() || null
        : formExtras[c.key]
    }
    if (modal === 'editar' && itemActual) body.id = itemActual.id

    const res = await fetch(apiPath, {
      method: modal === 'editar' ? 'PATCH' : 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    })
    setGuardando(false)

    if (!res.ok) {
      const d = await res.json().catch(() => ({}))
      toast.error(d.error || 'No se pudo guardar')
      return
    }
    toast.success(modal === 'editar' ? 'Cambios guardados' : 'Creado correctamente')
    cerrarModal()
    cargar()
    onCambio?.()
  }

  async function toggleActivo(item: Item) {
    const res = await fetch(apiPath, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: item.id, activo: !item.activo }),
    })
    if (!res.ok) { toast.error('No se pudo actualizar el estado'); return }
    cargar()
    onCambio?.()
  }

  async function confirmarEliminar() {
    if (!eliminando) return
    setGuardando(true)
    const res = await fetch(apiPath, {
      method: 'DELETE',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: eliminando.id }),
    })
    setGuardando(false)

    if (!res.ok) {
      const d = await res.json().catch(() => ({}))
      toast.error(d.error || 'No se pudo eliminar')
      return
    }
    toast.success('Eliminado correctamente')
    setEliminando(null)
    cargar()
    onCambio?.()
  }

  return (
    <div className="space-y-4">
      <div className="flex items-start justify-between gap-3">
        <div>
          <h2 className="text-lg font-bold text-text">{titulo}</h2>
          <p className="text-muted text-sm mt-0.5">{descripcion}</p>
        </div>
        <button
          onClick={abrirCrear}
          className="shrink-0 flex items-center gap-1.5 bg-accent hover:opacity-90 text-black font-bold text-sm py-2 px-4 rounded-xl transition-all"
        >
          <Plus size={16} /> Agregar
        </button>
      </div>

      <div className="relative">
        <Search size={16} className="absolute left-3 top-1/2 -translate-y-1/2 text-faint pointer-events-none" />
        <input
          type="text"
          placeholder={`Buscar en ${titulo.toLowerCase()}...`}
          value={busqueda}
          onChange={e => setBusqueda(e.target.value)}
          className="w-full bg-bg border border-border text-text rounded-xl pl-9 pr-3 py-2 text-sm focus:outline-none focus:border-accent transition-colors"
        />
      </div>

      <div className="bg-surface border border-border rounded-xl overflow-hidden">
        {loading ? (
          <div className="divide-y divide-surface2">
            {[0, 1, 2].map(i => (
              <div key={i} className="px-4 py-3.5 flex items-center gap-3 animate-pulse">
                <div className="h-4 bg-surface2 rounded w-1/3" />
                <div className="h-5 bg-surface2 rounded-full w-16 ml-auto" />
              </div>
            ))}
          </div>
        ) : errorCarga ? (
          <p role="alert" className="p-8 text-center text-brand-red text-sm">{errorCarga}</p>
        ) : filtrados.length === 0 ? (
          <p className="p-8 text-center text-muted text-sm">
            {items.length === 0
              ? `Todavía no hay ${titulo.toLowerCase()}. Usá "+ Agregar" para crear el primero.`
              : 'Ningún resultado para tu búsqueda.'}
          </p>
        ) : (
          <div className="divide-y divide-surface2">
            {filtrados.map(item => (
              // En el celular, si el nombre y su resumen (CUIT, condición) no entran junto a los botones,
              // el texto toma el renglón entero y los botones bajan a la derecha. Desde sm, una línea con «…».
              <div key={item.id} className={`px-4 py-3 flex flex-wrap sm:flex-nowrap items-center gap-x-3 gap-y-2 ${!item.activo ? 'opacity-50' : ''}`}>
                <span className="min-w-0 flex-auto text-sm text-text break-words sm:flex-1 sm:truncate">
                  {item.nombre}
                  {resumenFila?.(item)}
                </span>
                {/* Los tres botones bajan juntos: nunca queda «Activo» arriba y el lápiz abajo. */}
                <div className="ml-auto flex shrink-0 items-center gap-3">
                <button
                  onClick={() => toggleActivo(item)}
                  title={item.activo ? 'Desactivar' : 'Activar'}
                  className={`flex items-center gap-1.5 text-xs px-2.5 py-1 rounded-full border transition-colors shrink-0 ${
                    item.activo ? 'bg-green-bg border-success text-success' : 'bg-surface2 border-border text-faint'
                  }`}
                >
                  <span className={`w-1.5 h-1.5 rounded-full ${item.activo ? 'bg-success' : 'bg-faint'}`} />
                  {item.activo ? 'Activo' : 'Inactivo'}
                </button>
                <button
                  onClick={() => abrirEditar(item)}
                  title="Editar"
                  aria-label={`Editar ${item.nombre}`}
                  className="w-8 h-8 shrink-0 flex items-center justify-center rounded-lg text-muted hover:text-accent hover:bg-surface2 transition-colors"
                >
                  <Pencil size={15} />
                </button>
                <button
                  onClick={() => setEliminando(item)}
                  title="Eliminar"
                  aria-label={`Eliminar ${item.nombre}`}
                  className="w-8 h-8 shrink-0 flex items-center justify-center rounded-lg text-muted hover:text-red-400 hover:bg-red-900/20 transition-colors"
                >
                  <Trash2 size={15} />
                </button>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>

      <Modal open={modal !== null} onClose={cerrarModal} title={modal === 'editar' ? `Editar ${nombreSingular}` : `Nuevo ${nombreSingular}`}>
        <div className="space-y-4">
          <div>
            <label className="block text-xs font-semibold text-accent uppercase tracking-wider mb-1.5">Nombre</label>
            <input
              autoFocus
              className={controlClass}
              value={formNombre}
              onChange={e => setFormNombre(e.target.value)}
              onKeyDown={e => e.key === 'Enter' && guardar()}
            />
          </div>
          {(camposExtra ?? [])
            .filter(c => !c.dependeDe || checkboxMarcado(c.dependeDe))
            .map(c => (
              <div key={c.key}>
                {c.tipo === 'numero' && (
                  <>
                    <label className="block text-xs font-semibold text-accent uppercase tracking-wider mb-1.5">{c.label}</label>
                    <InputNumero
                      placeholder="0"
                      className={controlClass}
                      value={formExtras[c.key] === '' || formExtras[c.key] == null ? null : Number(formExtras[c.key])}
                      onChange={v => setFormExtras(prev => ({ ...prev, [c.key]: v == null ? '' : String(v) }))}
                      onKeyDown={e => e.key === 'Enter' && guardar()}
                    />
                  </>
                )}
                {c.tipo === 'checkbox' && (
                  <div className="flex items-center gap-2">
                    <input
                      id={`campo-extra-${c.key}`}
                      type="checkbox"
                      className="w-4 h-4 accent-accent cursor-pointer shrink-0"
                      checked={c.invertido ? !formExtras[c.key] : !!formExtras[c.key]}
                      onChange={e => {
                        const checked = e.target.checked
                        setFormExtras(prev => ({ ...prev, [c.key]: c.invertido ? !checked : checked }))
                      }}
                    />
                    <label htmlFor={`campo-extra-${c.key}`} className="text-sm text-text flex items-center cursor-pointer">
                      {c.label}
                      {c.ayuda && <HelpTooltip text={c.ayuda} />}
                    </label>
                  </div>
                )}
                {c.tipo === 'texto' && (
                  <>
                    <label htmlFor={`campo-extra-${c.key}`} className="block text-xs font-semibold text-accent uppercase tracking-wider mb-1.5">{c.label}</label>
                    <input
                      id={`campo-extra-${c.key}`}
                      className={controlClass}
                      placeholder={c.placeholder}
                      inputMode={c.inputMode}
                      value={String(formExtras[c.key] ?? '')}
                      onChange={e => setFormExtras(prev => ({ ...prev, [c.key]: e.target.value }))}
                      onKeyDown={e => e.key === 'Enter' && guardar()}
                    />
                  </>
                )}
                {c.tipo === 'select' && (
                  <>
                    <label className="block text-xs font-semibold text-accent uppercase tracking-wider mb-1.5">{c.label}</label>
                    <select
                      className={controlClass}
                      value={String(formExtras[c.key] ?? '')}
                      onChange={e => setFormExtras(prev => ({ ...prev, [c.key]: e.target.value }))}
                    >
                      {c.opciones.map(o => <option key={o.valor} value={o.valor}>{o.label}</option>)}
                    </select>
                  </>
                )}
              </div>
            ))}
          <div className="flex gap-2 pt-1">
            <button onClick={cerrarModal} className="flex-1 py-2.5 border border-border rounded-xl text-sm font-medium text-muted hover:text-text transition-colors">
              Cancelar
            </button>
            <button
              onClick={guardar}
              disabled={guardando || !formNombre.trim() || numerosFaltantes.length > 0}
              className="flex-1 py-2.5 bg-accent text-black rounded-xl text-sm font-bold disabled:opacity-40 transition-opacity"
            >
              {guardando ? 'Guardando...' : modal === 'editar' ? 'Guardar' : 'Crear'}
            </button>
          </div>
        </div>
      </Modal>

      <Modal open={!!eliminando} onClose={() => setEliminando(null)} title="Eliminar" accent="red">
        <p className="text-sm text-muted">
          ¿Eliminar <span className="text-text font-medium">{eliminando?.nombre}</span>? Esta acción no se puede deshacer.
        </p>
        <div className="flex gap-2 pt-4">
          <button onClick={() => setEliminando(null)} className="flex-1 py-2.5 border border-border rounded-xl text-sm font-medium text-muted hover:text-text transition-colors">
            Cancelar
          </button>
          <button onClick={confirmarEliminar} disabled={guardando} className="flex-1 py-2.5 bg-red-600 text-white rounded-xl text-sm font-bold disabled:opacity-40 hover:bg-red-500 transition-colors">
            {guardando ? 'Eliminando...' : 'Eliminar'}
          </button>
        </div>
      </Modal>

      <ToastStack toasts={toast.toasts} onDismiss={toast.dismiss} />
    </div>
  )
}
