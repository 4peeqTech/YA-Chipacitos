'use client'

import { useCallback, useEffect, useMemo, useState } from 'react'
import { useRouter } from 'next/navigation'
import {
  IconArrowDown, IconArrowUp, IconChevronDown, IconDeviceFloppy, IconEye, IconEyeOff, IconLoader2, IconPencil, IconPlus,
} from '@tabler/icons-react'
import type { useToasts } from '@/components/ui/Toast'
import { useConfirmar } from '@/components/ui/ProveedorUI'
import { useAvisoSinGuardar } from '@/lib/hooks/useAvisoSinGuardar'
import { createClientTipado } from '@/lib/supabase/client'
import { TIPOS_VISITA, type CondicionItem, type TipoVisita } from '@/lib/supervision/tipos'
import { Tarjeta } from './ui'

// Editor de las secciones y preguntas del checklist (Supervisión › Lugares ›
// Checklist). Admin o la acción "Editar las listas de Supervisión"; el resto lo
// ve sin poder cambiarlo. Guarda por las funciones supervision_checklist_*
// (migración 20261204100000), que también exigen la acción.
//
// Las visitas guardan solo el ID de cada pregunta: corregir la redacción
// conserva el ID (las visitas anteriores muestran el texto nuevo); si cambia lo
// que se controla, "Es otra pregunta" desactiva la vieja y crea una nueva.

interface Bloque { id: string; titulo: string; referencia: string; orden: number; tipos: TipoVisita[]; activo: boolean }
interface Item {
  id: string; bloque_id: string; texto: string; orden: number
  condicion: CondicionItem | null; con_monto: boolean; parametro: string | null; activo: boolean
}

type Edicion =
  | { clase: 'bloque'; id: string | null; titulo: string; referencia: string; tipos: TipoVisita[] }
  | { clase: 'item'; id: string | null; bloque_id: string; texto: string; condicion: string; con_monto: boolean; nueva: boolean }

/** Qué hace cada condición, para quien edita. */
const CONDICIONES: Record<CondicionItem, string> = {
  horno_rotativo: 'Solo con horno rotativo',
  horno_convector: 'Solo con horno convector',
  jugo: 'Solo si prepara jugo',
  cocina: 'Solo si cocina y vende cocido',
  freezer_ya: 'Solo con freezer de Ya!',
  horno_cliente: 'Solo si cocina con horno propio',
  horno_ya: 'Solo si cocina con horno de Ya!',
  con_equipos: 'Solo si tiene equipos de Ya!',
}
/** Las condiciones dependen de datos que solo tienen las sucursales o los mayoristas. */
const CONDICIONES_DE: Record<TipoVisita, CondicionItem[]> = {
  sucursal: ['horno_rotativo', 'horno_convector', 'jugo'],
  fabrica: [],
  deposito: [],
  mayorista: ['cocina', 'freezer_ya', 'horno_cliente', 'horno_ya', 'con_equipos'],
}

const CAMPO = 'min-h-[44px] w-full rounded-xl border border-border bg-surface2 px-3 py-2 text-sm text-text placeholder:text-faint focus:border-accent focus:outline-none disabled:opacity-60'
const BOTON_ICONO = 'inline-flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border border-border text-muted hover:border-accent hover:text-accent disabled:cursor-not-allowed disabled:opacity-30 disabled:hover:border-border disabled:hover:text-muted'
const BOTON_PRIMARIO = 'inline-flex min-h-[44px] items-center justify-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-bold text-black hover:opacity-90 disabled:cursor-not-allowed disabled:bg-surface2 disabled:text-faint'
const BOTON_SECUNDARIO = 'inline-flex min-h-[44px] items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-muted hover:border-accent hover:text-text'
const ETIQUETA = 'text-2xs font-semibold uppercase tracking-wider text-muted'

function mensajeError(error: { code?: string; message?: string } | null): string {
  if (error?.code === '42501') return 'Tu usuario no puede editar el checklist. Lo hace quien puede editar las listas de Supervisión.'
  if (error?.code === '22023' && error.message) return error.message
  return 'No se pudo guardar. Revisá la conexión y probá de nuevo.'
}

interface Props {
  puedeEditar: boolean
  toast: ReturnType<typeof useToasts>
}

export default function ChecklistEditor({ puedeEditar, toast }: Props) {
  const [supabase] = useState(() => createClientTipado())
  const router = useRouter()
  const confirmar = useConfirmar()
  const [tipo, setTipo] = useState<TipoVisita>('sucursal')
  const [bloques, setBloques] = useState<Bloque[]>([])
  const [items, setItems] = useState<Item[]>([])
  const [cargando, setCargando] = useState(true)
  const [errorCarga, setErrorCarga] = useState(false)
  const [verDesactivadas, setVerDesactivadas] = useState(false)
  const [abiertos, setAbiertos] = useState<Set<string>>(new Set())
  const [edicion, setEdicion] = useState<Edicion | null>(null)
  const [original, setOriginal] = useState<Edicion | null>(null)
  const [ocupado, setOcupado] = useState(false)

  const hayCambios = !!edicion && JSON.stringify(edicion) !== JSON.stringify(original)
  useAvisoSinGuardar(hayCambios)

  const cargar = useCallback(async () => {
    const [b, i] = await Promise.all([
      supabase.from('supervision_bloques').select('id, titulo, referencia, orden, tipos, activo').order('orden').order('id'),
      supabase.from('supervision_items').select('id, bloque_id, texto, orden, condicion, con_monto, parametro, activo').order('orden').order('id'),
    ])
    setCargando(false)
    if (b.error || i.error) { setErrorCarga(true); return false }
    setErrorCarga(false)
    setBloques((b.data ?? []).map(x => ({ ...x, tipos: (x.tipos?.length ? x.tipos : ['sucursal']) as TipoVisita[] })))
    setItems((i.data ?? []) as Item[])
    return true
  }, [supabase])

  useEffect(() => { void cargar() }, [cargar]) // eslint-disable-line react-hooks/set-state-in-effect

  const bloquesTipo = useMemo(
    () => bloques.filter(b => b.tipos.includes(tipo) && (verDesactivadas || b.activo)),
    [bloques, tipo, verDesactivadas])
  const itemsDe = useCallback(
    (bloqueId: string) => items.filter(i => i.bloque_id === bloqueId && (verDesactivadas || i.activo)),
    [items, verDesactivadas])
  const activasTipo = useMemo(() => {
    const ids = new Set(bloques.filter(b => b.tipos.includes(tipo) && b.activo).map(b => b.id))
    return items.filter(i => i.activo && ids.has(i.bloque_id)).length
  }, [bloques, items, tipo])

  /** Después de guardar: recarga el editor y la página (Nueva visita usa el catálogo del servidor). */
  async function despues(mensaje: string) {
    await cargar()
    router.refresh()
    toast.success(mensaje)
  }

  function abrir(e: Edicion) {
    const seguir = () => {
      setEdicion(e)
      setOriginal(e)
      if (e.clase === 'item') setAbiertos(prev => new Set(prev).add(e.bloque_id))
    }
    if (!hayCambios) { seguir(); return }
    confirmar({
      titulo: 'Cambios sin guardar',
      mensaje: 'Estás editando otra pregunta o sección. Si seguís, esos cambios se pierden.',
      textoConfirmar: 'Descartar cambios',
      textoCancelar: 'Seguir editando',
      peligroso: true,
      onConfirmar: seguir,
    })
  }
  const cerrar = () => { setEdicion(null); setOriginal(null) }

  async function guardar() {
    if (!edicion) return
    setOcupado(true)
    if (edicion.clase === 'bloque') {
      const { error } = await supabase.rpc('supervision_checklist_guardar_bloque', {
        p_id: edicion.id, p_titulo: edicion.titulo, p_referencia: edicion.referencia, p_tipos: edicion.tipos,
      })
      setOcupado(false)
      if (error) { toast.error(mensajeError(error)); return }
      cerrar()
      await despues(edicion.id ? 'Sección guardada' : 'Sección agregada')
      return
    }
    const textoCambio = !!edicion.id && original?.clase === 'item' && edicion.texto.trim() !== original.texto.trim()
    const { data, error } = await supabase.rpc('supervision_checklist_guardar_item', {
      p_id: edicion.id, p_bloque_id: edicion.bloque_id, p_texto: edicion.texto,
      p_condicion: edicion.condicion || null, p_con_monto: edicion.con_monto, p_nueva: textoCambio && edicion.nueva,
    })
    setOcupado(false)
    if (error) { toast.error(mensajeError(error)); return }
    cerrar()
    if (typeof data === 'string') setAbiertos(prev => new Set(prev).add(edicion.bloque_id))
    await despues(!edicion.id ? 'Pregunta agregada' : textoCambio && edicion.nueva ? 'Pregunta nueva guardada; la anterior quedó desactivada' : 'Pregunta guardada')
  }

  async function mover(clase: 'bloque' | 'item', lista: { id: string }[], indice: number, paso: -1 | 1) {
    const destino = indice + paso
    if (destino < 0 || destino >= lista.length) return
    const ids = lista.map(x => x.id)
    ;[ids[indice], ids[destino]] = [ids[destino], ids[indice]]
    setOcupado(true)
    const { error } = await supabase.rpc('supervision_checklist_ordenar', { p_clase: clase, p_ids: ids })
    setOcupado(false)
    if (error) { toast.error(mensajeError(error)); return }
    await cargar()
    router.refresh()
  }

  async function activar(clase: 'bloque' | 'item', id: string, activo: boolean) {
    setOcupado(true)
    const { error } = await supabase.rpc('supervision_checklist_activar', { p_clase: clase, p_id: id, p_activo: activo })
    setOcupado(false)
    if (error) { toast.error(mensajeError(error)); return }
    const que = clase === 'bloque' ? 'Sección' : 'Pregunta'
    await despues(activo ? `${que} activada` : `${que} desactivada. La volvés a activar desde "Ver desactivadas".`)
  }

  const alternar = (id: string) => setAbiertos(prev => {
    const n = new Set(prev)
    if (n.has(id)) n.delete(id)
    else n.add(id)
    return n
  })

  const nombreTipo = TIPOS_VISITA.find(t => t.valor === tipo)?.texto.toLowerCase() ?? ''
  const editandoBloqueNuevo = edicion?.clase === 'bloque' && edicion.id === null

  return (
    <Tarjeta titulo="Checklist"
      descripcion={puedeEditar
        ? 'Las secciones y preguntas que completa el supervisor. Las preguntas nuevas aparecen en las visitas que empiecen desde ahora. Si desactivás una, deja de verse también en las visitas en curso y en el detalle de las anteriores; las cerradas conservan su porcentaje.'
        : 'Las secciones y preguntas que completa el supervisor. Las cambia quien puede editar las listas de Supervisión.'}>
      <div className="flex flex-wrap items-center justify-between gap-2">
        <div role="group" aria-label="Tipo de visita" className="flex flex-wrap gap-1.5">
          {TIPOS_VISITA.map(t => (
            <button key={t.valor} type="button" aria-pressed={tipo === t.valor} onClick={() => setTipo(t.valor)}
              className={`min-h-[36px] rounded-full border px-3 text-xs font-semibold transition-colors ${
                tipo === t.valor ? 'border-accent bg-accent text-black' : 'border-border text-muted hover:border-accent/60 hover:text-text'
              }`}>
              {t.texto}
            </button>
          ))}
        </div>
        {puedeEditar && (
          <button type="button" aria-pressed={verDesactivadas} onClick={() => setVerDesactivadas(v => !v)}
            className="inline-flex min-h-[36px] items-center gap-1.5 rounded-full border border-border px-3 text-xs font-semibold text-muted hover:border-accent/60 hover:text-text aria-pressed:border-accent aria-pressed:text-text">
            {verDesactivadas ? <IconEye size={14} aria-hidden /> : <IconEyeOff size={14} aria-hidden />}
            Ver desactivadas
          </button>
        )}
      </div>

      {cargando ? (
        <p className="flex items-center gap-2 py-6 text-sm text-muted"><IconLoader2 size={16} className="animate-spin" aria-hidden /> Cargando el checklist…</p>
      ) : errorCarga ? (
        <p role="alert" className="rounded-card border border-brand-red/40 bg-danger-bg px-4 py-3 text-sm text-brand-red">
          No se pudo traer el checklist. Revisá la conexión y volvé a abrir esta sección.
        </p>
      ) : (
        <>
          <p className="text-xs text-muted">
            {bloquesTipo.filter(b => b.activo).length} secciones y {activasTipo} preguntas activas en la visita a {nombreTipo}.
          </p>

          {bloquesTipo.length === 0 && (
            <p className="rounded-xl border border-dashed border-border px-4 py-6 text-center text-sm text-muted">
              Todavía no hay secciones para este tipo de visita.
            </p>
          )}

          <ol className="space-y-2">
            {bloquesTipo.map((b, bi) => {
              const its = itemsDe(b.id)
              const abierto = abiertos.has(b.id)
              const editando = edicion?.clase === 'bloque' && edicion.id === b.id
              return (
                <li key={b.id} className={`rounded-xl border ${b.activo ? 'border-border' : 'border-dashed border-border opacity-70'} bg-surface2/40`}>
                  {editando ? (
                    <FormBloque edicion={edicion} setEdicion={setEdicion} onGuardar={guardar} onCancelar={cerrar} ocupado={ocupado} />
                  ) : (
                    <div className="flex flex-wrap items-center gap-2 p-2">
                      <button type="button" onClick={() => alternar(b.id)} aria-expanded={abierto}
                        className="flex min-h-[44px] min-w-0 flex-1 basis-full items-center gap-2 rounded-lg px-2 text-left hover:bg-surface2 sm:basis-0">
                        <IconChevronDown size={16} aria-hidden className={`shrink-0 text-muted transition-transform ${abierto ? '' : '-rotate-90'}`} />
                        <span className="min-w-0">
                          <span className="block text-sm font-bold text-text">
                            {b.titulo}
                            {!b.activo && <ChipDesactivada />}
                          </span>
                          <span className="block text-xs text-muted">
                            {its.filter(i => i.activo).length} preguntas
                            {b.referencia ? ` · ${b.referencia}` : ''}
                            {b.tipos.length > 1 ? ` · también en ${b.tipos.filter(t => t !== tipo).map(t => TIPOS_VISITA.find(x => x.valor === t)?.texto.toLowerCase()).join(', ')}` : ''}
                          </span>
                        </span>
                      </button>
                      {puedeEditar && (
                        <div className="ml-auto flex shrink-0 items-center gap-1">
                          <button type="button" className={BOTON_ICONO} disabled={ocupado || bi === 0} onClick={() => mover('bloque', bloquesTipo, bi, -1)}
                            aria-label={`Subir la sección ${b.titulo}`} title="Subir"><IconArrowUp size={16} /></button>
                          <button type="button" className={BOTON_ICONO} disabled={ocupado || bi === bloquesTipo.length - 1} onClick={() => mover('bloque', bloquesTipo, bi, 1)}
                            aria-label={`Bajar la sección ${b.titulo}`} title="Bajar"><IconArrowDown size={16} /></button>
                          <button type="button" className={BOTON_ICONO} disabled={ocupado}
                            onClick={() => abrir({ clase: 'bloque', id: b.id, titulo: b.titulo, referencia: b.referencia, tipos: b.tipos })}
                            aria-label={`Editar la sección ${b.titulo}`} title="Editar"><IconPencil size={16} /></button>
                          <BotonActivar activo={b.activo} ocupado={ocupado} nombre={`la sección ${b.titulo}`} onClick={() => activar('bloque', b.id, !b.activo)} />
                        </div>
                      )}
                    </div>
                  )}

                  {abierto && (
                    <div className="border-t border-border px-2 pb-2 pt-1 sm:px-3">
                      {its.length === 0 && <p className="px-1 py-3 text-sm text-muted">Esta sección no tiene preguntas.</p>}
                      <ol className="divide-y divide-border">
                        {its.map((it, ii) => {
                          const editandoItem = edicion?.clase === 'item' && edicion.id === it.id
                          if (editandoItem) {
                            return (
                              <li key={it.id} className="py-2">
                                <FormItem edicion={edicion} original={original} setEdicion={setEdicion} bloques={bloques.filter(x => x.tipos.includes(tipo) && (x.activo || x.id === b.id))}
                                  tipo={tipo} onGuardar={guardar} onCancelar={cerrar} ocupado={ocupado} />
                              </li>
                            )
                          }
                          return (
                            <li key={it.id} className={`flex flex-col gap-2 py-2.5 sm:flex-row sm:items-start ${it.activo ? '' : 'opacity-60'}`}>
                              {(() => {
                                const contenido = (
                                  <>
                                    <span className="block text-sm text-text">{it.texto}</span>
                                    {(it.condicion || it.con_monto || it.parametro || !it.activo) && (
                                      <span className="mt-1 flex flex-wrap gap-1">
                                        {!it.activo && <ChipDesactivada />}
                                        {it.condicion && <Chip>{CONDICIONES[it.condicion] ?? it.condicion}</Chip>}
                                        {it.con_monto && <Chip>Pide la diferencia en $</Chip>}
                                        {it.parametro && <Chip>Muestra un parámetro</Chip>}
                                      </span>
                                    )}
                                  </>
                                )
                                // Tocar la pregunta la edita; los botones de al lado son las otras acciones.
                                return puedeEditar ? (
                                  <button type="button" disabled={ocupado} title="Tocá para editar"
                                    onClick={() => abrir({ clase: 'item', id: it.id, bloque_id: it.bloque_id, texto: it.texto, condicion: it.condicion ?? '', con_monto: it.con_monto, nueva: false })}
                                    className="min-h-[44px] min-w-0 flex-1 rounded-lg px-2 py-1.5 text-left transition-colors hover:bg-surface2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-accent disabled:cursor-not-allowed">
                                    <span className="sr-only">Editar la pregunta: </span>
                                    {contenido}
                                  </button>
                                ) : (
                                  <div className="min-w-0 flex-1 px-1">{contenido}</div>
                                )
                              })()}
                              {puedeEditar && (
                                <div className="flex shrink-0 items-center gap-1 self-end sm:self-center">
                                  <button type="button" className={BOTON_ICONO} disabled={ocupado || ii === 0} onClick={() => mover('item', its, ii, -1)}
                                    aria-label="Subir la pregunta" title="Subir"><IconArrowUp size={16} /></button>
                                  <button type="button" className={BOTON_ICONO} disabled={ocupado || ii === its.length - 1} onClick={() => mover('item', its, ii, 1)}
                                    aria-label="Bajar la pregunta" title="Bajar"><IconArrowDown size={16} /></button>
                                  <BotonActivar activo={it.activo} ocupado={ocupado} nombre="la pregunta" onClick={() => activar('item', it.id, !it.activo)} />
                                </div>
                              )}
                            </li>
                          )
                        })}
                      </ol>
                      {puedeEditar && b.activo && (
                        edicion?.clase === 'item' && edicion.id === null && edicion.bloque_id === b.id ? (
                          <div className="border-t border-border pt-2">
                            <FormItem edicion={edicion} original={original} setEdicion={setEdicion} bloques={bloques.filter(x => x.tipos.includes(tipo) && x.activo)}
                              tipo={tipo} onGuardar={guardar} onCancelar={cerrar} ocupado={ocupado} />
                          </div>
                        ) : (
                          <button type="button" disabled={ocupado}
                            onClick={() => abrir({ clase: 'item', id: null, bloque_id: b.id, texto: '', condicion: '', con_monto: false, nueva: false })}
                            className="mt-1 inline-flex min-h-[44px] items-center gap-1.5 rounded-xl px-2 text-sm font-semibold text-accent hover:bg-surface2">
                            <IconPlus size={16} aria-hidden /> Agregar pregunta
                          </button>
                        )
                      )}
                    </div>
                  )}
                </li>
              )
            })}
          </ol>

          {puedeEditar && (
            editandoBloqueNuevo ? (
              <div className="rounded-xl border border-accent/50 bg-surface2/40">
                <FormBloque edicion={edicion} setEdicion={setEdicion} onGuardar={guardar} onCancelar={cerrar} ocupado={ocupado} />
              </div>
            ) : (
              <button type="button" disabled={ocupado}
                onClick={() => abrir({ clase: 'bloque', id: null, titulo: '', referencia: '', tipos: [tipo] })}
                className={BOTON_SECUNDARIO}>
                <IconPlus size={16} aria-hidden /> Agregar sección
              </button>
            )
          )}
        </>
      )}
    </Tarjeta>
  )
}

function Chip({ children }: { children: React.ReactNode }) {
  return <span className="rounded-full bg-surface2 px-2 py-0.5 text-2xs font-semibold text-muted">{children}</span>
}

function ChipDesactivada() {
  return <span className="ml-1.5 inline-block rounded-full border border-border px-2 py-0.5 align-middle text-2xs font-bold uppercase tracking-wider text-faint">Desactivada</span>
}

function BotonActivar({ activo, ocupado, nombre, onClick }: { activo: boolean; ocupado: boolean; nombre: string; onClick: () => void }) {
  return (
    <button type="button" className={BOTON_ICONO} disabled={ocupado} onClick={onClick}
      aria-label={`${activo ? 'Desactivar' : 'Activar'} ${nombre}`} title={activo ? 'Desactivar' : 'Activar'}>
      {activo ? <IconEyeOff size={16} /> : <IconEye size={16} />}
    </button>
  )
}

function Acciones({ onGuardar, onCancelar, ocupado, puedeGuardar }: { onGuardar: () => void; onCancelar: () => void; ocupado: boolean; puedeGuardar: boolean }) {
  return (
    <div className="flex flex-wrap justify-end gap-2">
      <button type="button" onClick={onCancelar} className={BOTON_SECUNDARIO}>Cancelar</button>
      <button type="button" onClick={onGuardar} disabled={ocupado || !puedeGuardar} className={BOTON_PRIMARIO}>
        {ocupado ? <IconLoader2 size={16} className="animate-spin" aria-hidden /> : <IconDeviceFloppy size={16} aria-hidden />}
        Guardar
      </button>
    </div>
  )
}

function FormBloque({ edicion, setEdicion, onGuardar, onCancelar, ocupado }: {
  edicion: Extract<Edicion, { clase: 'bloque' }>
  setEdicion: (e: Edicion) => void
  onGuardar: () => void
  onCancelar: () => void
  ocupado: boolean
}) {
  const cambiarTipo = (t: TipoVisita, si: boolean) =>
    setEdicion({ ...edicion, tipos: si ? [...edicion.tipos, t] : edicion.tipos.filter(x => x !== t) })
  return (
    <div className="space-y-3 p-3">
      <p className="text-sm font-bold text-text">{edicion.id ? 'Editar sección' : 'Sección nueva'}</p>
      <label className="block space-y-1">
        <span className={ETIQUETA}>Título</span>
        <input className={CAMPO} value={edicion.titulo} autoFocus placeholder="Ej.: Limpieza del salón"
          onChange={e => setEdicion({ ...edicion, titulo: e.target.value })} />
      </label>
      <label className="block space-y-1">
        <span className={ETIQUETA}>Referencia (opcional)</span>
        <input className={CAMPO} value={edicion.referencia} placeholder="Ej.: Horneado (23)"
          onChange={e => setEdicion({ ...edicion, referencia: e.target.value })} />
        <span className="block text-xs text-faint">Se le muestra al supervisor debajo del título, por ejemplo el punto del manual.</span>
      </label>
      <fieldset className="space-y-1">
        <legend className={ETIQUETA}>Aparece en la visita a</legend>
        <div className="flex flex-wrap gap-x-4 gap-y-1">
          {TIPOS_VISITA.map(t => (
            <label key={t.valor} className="inline-flex min-h-[44px] items-center gap-2 text-sm text-text">
              <input type="checkbox" className="h-4 w-4 accent-[var(--color-accent)]" checked={edicion.tipos.includes(t.valor)}
                onChange={e => cambiarTipo(t.valor, e.target.checked)} />
              {t.texto}
            </label>
          ))}
        </div>
      </fieldset>
      <Acciones onGuardar={onGuardar} onCancelar={onCancelar} ocupado={ocupado}
        puedeGuardar={!!edicion.titulo.trim() && edicion.tipos.length > 0} />
    </div>
  )
}

function FormItem({ edicion, original, setEdicion, bloques, tipo, onGuardar, onCancelar, ocupado }: {
  edicion: Extract<Edicion, { clase: 'item' }>
  original: Edicion | null
  setEdicion: (e: Edicion) => void
  bloques: Bloque[]
  tipo: TipoVisita
  onGuardar: () => void
  onCancelar: () => void
  ocupado: boolean
}) {
  const textoCambio = !!edicion.id && original?.clase === 'item' && edicion.texto.trim() !== original.texto.trim()
  const opciones = CONDICIONES_DE[tipo]
  const condiciones = edicion.condicion && !opciones.includes(edicion.condicion as CondicionItem)
    ? [...opciones, edicion.condicion as CondicionItem] : opciones
  return (
    <div className="space-y-3 rounded-xl border border-accent/50 bg-surface p-3">
      <p className="text-sm font-bold text-text">{edicion.id ? 'Editar pregunta' : 'Pregunta nueva'}</p>
      <label className="block space-y-1">
        <span className={ETIQUETA}>Pregunta</span>
        <textarea className={`${CAMPO} min-h-[88px] resize-y`} rows={3} value={edicion.texto} autoFocus
          placeholder="Escribila como algo que se cumple o no. Ej.: Las bandejas están limpias y sin restos."
          onChange={e => setEdicion({ ...edicion, texto: e.target.value })} />
      </label>

      {textoCambio && (
        <fieldset className="space-y-1 rounded-xl bg-surface2 p-3">
          <legend className="sr-only">Qué cambiaste</legend>
          <label className="flex min-h-[44px] items-start gap-2 text-sm text-text">
            <input type="radio" name="nueva" className="mt-1 h-4 w-4 accent-[var(--color-accent)]" checked={!edicion.nueva}
              onChange={() => setEdicion({ ...edicion, nueva: false })} />
            <span><b>Corregí la redacción.</b> <span className="text-muted">Controla lo mismo: las visitas anteriores van a mostrar el texto nuevo.</span></span>
          </label>
          <label className="flex min-h-[44px] items-start gap-2 text-sm text-text">
            <input type="radio" name="nueva" className="mt-1 h-4 w-4 accent-[var(--color-accent)]" checked={edicion.nueva}
              onChange={() => setEdicion({ ...edicion, nueva: true })} />
            <span><b>Es otra pregunta.</b> <span className="text-muted">Controla otra cosa: la anterior se desactiva y esta empieza de cero, sin pendientes de visitas viejas. Si hay una visita en curso, cerrala antes.</span></span>
          </label>
        </fieldset>
      )}

      <div className="grid gap-3 sm:grid-cols-2">
        <label className="block space-y-1">
          <span className={ETIQUETA}>Sección</span>
          <select className={CAMPO} value={edicion.bloque_id} onChange={e => setEdicion({ ...edicion, bloque_id: e.target.value })}>
            {bloques.map(b => <option key={b.id} value={b.id}>{b.titulo}</option>)}
          </select>
        </label>
        {condiciones.length > 0 && (
          <label className="block space-y-1">
            <span className={ETIQUETA}>Cuándo aparece</span>
            <select className={CAMPO} value={edicion.condicion} onChange={e => setEdicion({ ...edicion, condicion: e.target.value })}>
              <option value="">Siempre</option>
              {condiciones.map(c => <option key={c} value={c}>{CONDICIONES[c] ?? c}</option>)}
            </select>
          </label>
        )}
      </div>
      <label className="flex min-h-[44px] items-center gap-2 text-sm text-text">
        <input type="checkbox" className="h-4 w-4 accent-[var(--color-accent)]" checked={edicion.con_monto}
          onChange={e => setEdicion({ ...edicion, con_monto: e.target.checked })} />
        Pide la diferencia detectada en $ (como el arqueo)
      </label>
      <Acciones onGuardar={onGuardar} onCancelar={onCancelar} ocupado={ocupado} puedeGuardar={!!edicion.texto.trim()} />
    </div>
  )
}
