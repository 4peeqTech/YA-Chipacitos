'use client'

import { useMemo, useState, useTransition } from 'react'
import Link from 'next/link'
import { IconAlertTriangle, IconBuildingStore, IconLink, IconRefresh, IconSparkles } from '@tabler/icons-react'
import SearchInput from '@/components/ui/SearchInput'
import DataTable, { type Columna } from '@/components/ui/DataTable'
import EmptyState from '@/components/ui/EmptyState'
import { Chip } from '@/components/ui/Chip'
import ListaBuscable from '@/components/ui/ListaBuscable'
import { useToast } from '@/components/ui/ProveedorUI'
import { normalizar, type EstadoFudo, type FudoFila, type FudoSugerencia, type ItemNom } from '@/lib/nomenclador/tipos'
import type { DatosNomenclador } from './NomencladorClient'
import { ItemLinea, botonSecundario } from './comun'
import { decidirFudo, traerCatalogoFudo } from './acciones'
import FudoDecidirModal from './FudoDecidirModal'

// Pestaña Fudo del nomenclador (Nomenclador v2 · T3, canvas «Nomenclador:
// pestaña Fudo»). Cada fila de la tabla junta el mismo producto (mismo ID y
// mismo nombre) en los locales donde tiene la misma decisión: el 102 de
// Córdoba («CHEDDAR CONG.») y el de Paraguay («CHEDDAR HORNEADOS») salen en
// filas distintas. Las decisiones se aplican a toda la fila.

type Filtro = EstadoFudo | 'todos' | 'renombrados'

export interface GrupoFudo {
  clave: string
  fudoId: string
  nombre: string
  estado: EstadoFudo
  itemId: string | null
  filas: FudoFila[]
  categoria: string | null
  /** Algún local lo tiene con otro nombre que cuando se decidió. */
  nombresAnteriores: string[]
  enFudo: boolean
  sugerencia: FudoSugerencia | null
}

const ZONA = 'America/Argentina/Buenos_Aires'
export function fechaCorta(iso: string | null, conHora = false) {
  if (!iso) return ''
  return new Date(iso).toLocaleString('es-AR', {
    timeZone: ZONA, day: '2-digit', month: '2-digit',
    ...(conHora ? { hour: '2-digit', minute: '2-digit' } : {}),
  })
}

/** Junta las filas de Fudo en filas de pantalla y les pone la sugerencia más votada. */
export function agruparFudo(filas: FudoFila[], sugerencias: FudoSugerencia[]): GrupoFudo[] {
  const sugPor = new Map(sugerencias.map(s => [`${s.local}|${s.fudo_id}`, s]))
  const grupos = new Map<string, GrupoFudo>()
  for (const f of filas) {
    const clave = `${f.fudo_id}|${normalizar(f.nombre).replace(/\s+/g, ' ').trim()}|${f.estado}|${f.item_id ?? ''}|${f.en_fudo}`
    let g = grupos.get(clave)
    if (!g) {
      g = { clave, fudoId: f.fudo_id, nombre: f.nombre, estado: f.estado, itemId: f.item_id, filas: [], categoria: f.categoria_fudo,
        nombresAnteriores: [], enFudo: f.en_fudo, sugerencia: null }
      grupos.set(clave, g)
    }
    g.filas.push(f)
    if (f.nombre_anterior && !g.nombresAnteriores.includes(f.nombre_anterior)) g.nombresAnteriores.push(f.nombre_anterior)
  }
  for (const g of grupos.values()) {
    if (g.estado !== 'nuevo') continue
    const votos = new Map<string, { s: FudoSugerencia; n: number }>()
    for (const f of g.filas) {
      const s = sugPor.get(`${f.local}|${f.fudo_id}`)
      if (!s) continue
      const k = `${s.estado}|${s.item_id ?? ''}`
      const v = votos.get(k)
      if (v) v.n++
      else votos.set(k, { s, n: 1 })
    }
    g.sugerencia = [...votos.values()].sort((a, b) => b.n - a.n)[0]?.s ?? null
  }
  return [...grupos.values()].sort((a, b) =>
    (Number(a.fudoId) || 0) - (Number(b.fudoId) || 0) || a.fudoId.localeCompare(b.fudoId) || a.nombre.localeCompare(b.nombre))
}

function EstadoBadge({ estado }: { estado: EstadoFudo }) {
  if (estado === 'vinculado') return (
    <span className="inline-flex items-center gap-1 whitespace-nowrap rounded-full bg-green-bg px-2 py-0.5 text-2xs font-semibold text-success">
      <IconLink size={12} /> Vinculado
    </span>
  )
  if (estado === 'no_controla') return <span className="whitespace-nowrap rounded-full bg-surface2 px-2 py-0.5 text-2xs font-semibold text-muted">No se controla</span>
  return <span className="whitespace-nowrap rounded-full bg-info-bg px-2 py-0.5 text-2xs font-semibold text-info">Nuevo</span>
}

function Locales({ filas, max = 3 }: { filas: FudoFila[]; max?: number }) {
  const nombres = filas.map(f => f.local.replace(/^YA! /, ''))
  const chip = 'whitespace-nowrap rounded-md border border-border px-1.5 py-0.5 text-2xs text-muted'
  if (nombres.length > max) {
    return <span className={chip} title={filas.map(f => f.local).join(', ')}>{nombres.length} locales</span>
  }
  return <span className="flex flex-wrap gap-1">{nombres.map(n => <span key={n} className={chip}>{n}</span>)}</span>
}

export default function FudoPanel({ datos, onAbrirItem }: { datos: DatosNomenclador; onAbrirItem: (id: string) => void }) {
  const { items, fudo, fudoLocales, fudoSugerencias } = datos
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const porId = useMemo(() => new Map(items.map(i => [i.id, i])), [items])

  const [filtro, setFiltro] = useState<Filtro>('nuevo')
  const [local, setLocal] = useState('')
  const [busqueda, setBusqueda] = useState('')
  const [decidiendo, setDecidiendo] = useState<{ grupo: GrupoFudo; modo: 'vinculado' | 'no_controla' } | null>(null)

  const localesConCatalogo = useMemo(() => [...new Set(fudo.map(f => f.local))].sort(), [fudo])
  const grupos = useMemo(
    () => agruparFudo(local ? fudo.filter(f => f.local === local) : fudo, fudoSugerencias),
    [fudo, fudoSugerencias, local],
  )
  const visibles = grupos.filter(g => g.enFudo)
  const cuenta = {
    nuevo: visibles.filter(g => g.estado === 'nuevo').length,
    vinculado: visibles.filter(g => g.estado === 'vinculado').length,
    no_controla: visibles.filter(g => g.estado === 'no_controla').length,
    renombrados: visibles.filter(g => g.nombresAnteriores.length > 0).length,
  }

  const filtrados = useMemo(() => {
    const q = normalizar(busqueda.trim())
    return grupos.filter(g => {
      const pasa = filtro === 'todos' ? true
        : filtro === 'renombrados' ? g.enFudo && g.nombresAnteriores.length > 0
        : g.enFudo && g.estado === filtro
      if (!pasa) return false
      if (!q) return true
      const it = g.itemId ? porId.get(g.itemId) : undefined
      const texto = normalizar(`${g.fudoId} ${g.nombre} ${g.categoria ?? ''} ${it?.codigo ?? ''} ${it?.nombre ?? ''}`)
      return q.split(/\s+/).every(p => texto.includes(p))
    })
  }, [grupos, filtro, busqueda, porId])

  // Otros productos con el mismo ID en otros locales: el aviso del modal.
  const porIdFudo = useMemo(() => {
    const m = new Map<string, FudoFila[]>()
    for (const f of fudo) m.set(f.fudo_id, [...(m.get(f.fudo_id) ?? []), f])
    return m
  }, [fudo])

  const conError = fudoLocales.filter(l => l.ultimo_error)
  const ultimaVez = fudoLocales.map(l => l.ultima_ok).filter(Boolean).sort().at(-1) ?? null

  function traerAhora() {
    startTransition(async () => {
      const r = await traerCatalogoFudo({ local: local || null })
      if (!r.ok) { toast.error(r.error); return }
      if (r.data.fallaron.length) toast.error(`No se pudo traer: ${r.data.fallaron.join(', ')}`)
      else toast.success(r.data.texto)
    })
  }

  function decidir(grupo: GrupoFudo, estado: EstadoFudo, itemId: string | null, mensaje: string) {
    startTransition(async () => {
      const r = await decidirFudo({ filas: grupo.filas.map(f => ({ local: f.local, fudoId: f.fudo_id })), estado, itemId })
      if (!r.ok) { toast.error(r.error); return }
      toast.success(mensaje)
    })
  }

  const celdaItem = (g: GrupoFudo) => {
        if (g.estado === 'vinculado') {
          const it = g.itemId ? porId.get(g.itemId) : undefined
          return it
            ? <button type="button" onClick={() => onAbrirItem(it.id)} className="min-w-0 text-left hover:underline"><ItemLinea item={it} /></button>
            : <span className="text-muted">Ítem borrado</span>
        }
        if (g.estado === 'no_controla') {
          const f = g.filas.find(x => x.decidido_en)
          return <span className="text-xs text-muted">{f ? `Decidido${f.decidido_por_nombre ? ` por ${f.decidido_por_nombre}` : ''} el ${fechaCorta(f.decidido_en)}` : 'Decidido'}</span>
        }
        const s = g.sugerencia
        if (!s) return <span className="text-xs text-faint">Sin sugerencia</span>
        const it = s.item_id ? porId.get(s.item_id) : undefined
        return (
          <span className="block space-y-0.5">
            {s.estado === 'vinculado' && it ? <ItemLinea item={it} /> : <span className="text-sm">No se controla</span>}
            <span className="flex items-start gap-1 text-xs text-muted"><IconSparkles size={13} className="mt-0.5 shrink-0" /> Sugerido: {s.motivo}</span>
          </span>
        )
      }

  const celdaAcciones = (g: GrupoFudo) => {
        const btn = 'min-h-11 whitespace-nowrap rounded-lg px-3 text-sm font-medium transition-colors disabled:opacity-50 sm:min-h-9'
        return (
          <span className="flex flex-wrap gap-1.5 xl:justify-end">
            {g.nombresAnteriores.length > 0 && g.estado !== 'nuevo' && (
              <button type="button" disabled={pendiente} className={`${btn} border border-border hover:border-accent`}
                onClick={() => decidir(g, g.estado, g.itemId, 'Listo: queda como estaba.')}>
                Sigue bien
              </button>
            )}
            {g.estado === 'nuevo' && (
              <>
                <button type="button" disabled={pendiente} className={`${btn} border border-border hover:border-accent`}
                  onClick={() => setDecidiendo({ grupo: g, modo: 'vinculado' })}>
                  Vincular
                </button>
                <button type="button" disabled={pendiente} className={`${btn} text-muted hover:bg-surface2 hover:text-text`}
                  onClick={() => setDecidiendo({ grupo: g, modo: 'no_controla' })}>
                  No se controla
                </button>
              </>
            )}
            {g.estado === 'vinculado' && (
              <button type="button" disabled={pendiente} className={`${btn} text-muted hover:bg-surface2 hover:text-text`}
                onClick={() => setDecidiendo({ grupo: g, modo: 'vinculado' })}>
                Cambiar
              </button>
            )}
            {g.estado !== 'nuevo' && (
              <button type="button" disabled={pendiente} className={`${btn} text-muted hover:bg-surface2 hover:text-text`}
                onClick={() => decidir(g, 'nuevo', null, 'Vuelve a Nuevos.')}>
                Deshacer
              </button>
            )}
          </span>
        )
      }

  const columnas: Columna<GrupoFudo>[] = [
    {
      key: 'id', header: 'ID', ocultarHasta: 'sm', ordenar: g => Number(g.fudoId) || 0,
      render: g => <span className="font-mono text-xs text-muted">{g.fudoId}</span>,
    },
    {
      key: 'producto', header: 'Producto en Fudo', className: 'xl:min-w-52', ordenar: g => normalizar(g.nombre),
      render: g => (
        <span className="block space-y-1">
          <span className="block">{g.nombre}</span>
          {g.categoria && <span className="block text-xs text-muted">{g.categoria}</span>}
          {/* Hasta 1280 px no entran todas las columnas: locales y estado van acá. */}
          <span className="flex flex-wrap items-center gap-1.5 xl:hidden">
            <span className="font-mono text-2xs text-muted sm:hidden">ID {g.fudoId}</span>
            <Locales filas={g.filas} max={2} />
            {filtro === 'todos' || filtro === 'renombrados' ? <EstadoBadge estado={g.estado} /> : null}
          </span>
          {g.nombresAnteriores.length > 0 && (
            <span className="block text-xs text-warning">Cambió el nombre en Fudo. Antes: «{g.nombresAnteriores.join('», «')}»</span>
          )}
          {!g.enFudo && <span className="block text-xs text-muted">Ya no está en la carta de Fudo</span>}
          {/* Hasta 1280 px el ítem y los botones van debajo del producto. */}
          <span className="block space-y-2 pt-1 xl:hidden">
            <span className="block">{celdaItem(g)}</span>
            <span className="block">{celdaAcciones(g)}</span>
          </span>
        </span>
      ),
    },
    { key: 'locales', header: 'Locales', ocultarHasta: 'xl', render: g => <Locales filas={g.filas} /> },
    { key: 'estado', header: 'Estado', ocultarHasta: 'xl', ordenar: g => g.estado, render: g => <EstadoBadge estado={g.estado} /> },
    {
      key: 'item', header: 'Ítem del nomenclador', className: 'min-w-52', ocultarHasta: 'xl', render: celdaItem,
    },
    {
      key: 'acciones', header: <span className="sr-only">Acciones</span>, alinear: 'right', ocultarHasta: 'xl', render: celdaAcciones,
    },
  ]

  return (
    <div className="space-y-3">
      {conError.length > 0 && (
        <div className="flex gap-2.5 rounded-xl bg-warning-bg p-3 text-sm">
          <IconAlertTriangle size={18} className="mt-0.5 shrink-0 text-warning" />
          <div className="space-y-1">
            {conError.map(l => <p key={l.local}><b>{l.local}</b>: {l.ultimo_error}</p>)}
            <p><Link href="/admin/integraciones/fudo" className="underline">Ir a Conexión Fudo</Link></p>
          </div>
        </div>
      )}

      <div className="flex flex-wrap items-center gap-2">
        {/* En el celular los chips van en una fila que se desliza, para que la lista asome en la primera pantalla. */}
        <div className="-mx-4 flex gap-1.5 overflow-x-auto px-4 pb-1 sm:mx-0 sm:flex-wrap sm:overflow-visible sm:px-0 sm:pb-0 [&>*]:shrink-0" role="group" aria-label="Estado">
          <Chip active={filtro === 'nuevo'} onClick={() => setFiltro('nuevo')}>Nuevos · {cuenta.nuevo}</Chip>
          <Chip active={filtro === 'vinculado'} onClick={() => setFiltro('vinculado')}>Vinculados · {cuenta.vinculado}</Chip>
          <Chip active={filtro === 'no_controla'} onClick={() => setFiltro('no_controla')}>No se controla · {cuenta.no_controla}</Chip>
          {cuenta.renombrados > 0 && (
            <Chip active={filtro === 'renombrados'} onClick={() => setFiltro('renombrados')}>Cambiaron de nombre · {cuenta.renombrados}</Chip>
          )}
          <Chip active={filtro === 'todos'} onClick={() => setFiltro('todos')}>Todos</Chip>
        </div>
      </div>

      <div className="flex flex-wrap items-center gap-2">
        <SearchInput value={busqueda} onChange={setBusqueda} placeholder="Buscar producto, ID o ítem" className="min-w-52 flex-1" />
        <ListaBuscable value={local} onChange={setLocal} vacio={`Todos los locales (${localesConCatalogo.length})`} aria-label="Local"
          className="w-full sm:w-60" opciones={localesConCatalogo.map(l => ({ value: l, label: l }))} />
        <span className="flex items-center gap-2 sm:ml-auto">
          {ultimaVez && <span className="text-xs text-muted">Traído {fechaCorta(ultimaVez, true)}</span>}
          <button type="button" onClick={traerAhora} disabled={pendiente} className={botonSecundario}>
            <IconRefresh size={16} className={pendiente ? 'animate-spin' : ''} /> {pendiente ? 'Trayendo…' : 'Traer ahora'}
          </button>
        </span>
      </div>

      <p className="hidden text-xs text-muted sm:block">
        Cada fila es un producto de Fudo con el mismo ID y el mismo nombre en los locales que muestra. Si un ID es otro producto en otro local, va en otra fila.
        Lo que se decide acá no cambia nada en Fudo.
      </p>

      <DataTable
        filas={filtrados}
        columnas={columnas}
        filaKey={g => g.clave}
        filaClassName={g => (g.enFudo ? '' : 'opacity-60')}
        vacio={
          <EmptyState icono={IconBuildingStore}
            titulo={fudo.length === 0 ? 'Todavía no se trajo el catálogo de Fudo' : filtro === 'nuevo' ? 'No hay productos nuevos sin decidir' : 'Ningún producto coincide'}
            descripcion={fudo.length === 0 ? 'Tocá Traer ahora: se trae solo, además, todos los días a las 6.' : undefined} />
        }
      />

      {decidiendo && (
        <FudoDecidirModal
          grupo={decidiendo.grupo}
          modo={decidiendo.modo}
          items={items.filter((i: ItemNom) => i.estado === 'activo')}
          mismoIdEnOtros={(porIdFudo.get(decidiendo.grupo.fudoId) ?? [])
            .filter(f => normalizar(f.nombre).replace(/\s+/g, ' ').trim() !== normalizar(decidiendo.grupo.nombre).replace(/\s+/g, ' ').trim())}
          onCerrar={() => setDecidiendo(null)}
        />
      )}
    </div>
  )
}
