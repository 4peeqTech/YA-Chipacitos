'use client'

import { useMemo, useState } from 'react'
import { IconChevronRight, IconHistory, IconListTree, IconPlus } from '@tabler/icons-react'
import AyudaLink from '@/components/ui/AyudaLink'
import PageHeader from '@/components/ui/PageHeader'
import SearchInput from '@/components/ui/SearchInput'
import EmptyState from '@/components/ui/EmptyState'
import { ChipGroup } from '@/components/ui/Chip'
import Pestanas, { panelDe } from '@/components/ui/Pestanas'
import { ETIQUETA_USO, buscarCuentas, rutaDe, type CuentaPlan } from '@/lib/gastos/plan'
import type { CambioPlan, LineaResumen } from '@/lib/gastos/planEditar'
import AgregarCuenta from './AgregarCuenta'
import EditarCuenta from './EditarCuenta'
import HistorialPlan from './HistorialPlan'
import LineasResumen from './LineasResumen'
import { botonPrimario } from './campos'

type Vista = 'todo' | 'gastos' | 'apagadas'

/** Lo que necesita quien puede editar; null = solo mira. `cambios` null = no se pudo traer el historial. */
export interface Edicion { lineas: LineaResumen[]; cambios: CambioPlan[] | null }

const VISTAS: { value: Vista; label: string }[] = [
  { value: 'todo', label: 'Todo el plan' },
  { value: 'gastos', label: 'Las que se eligen en Gastos' },
]

const enVista = (c: CuentaPlan, vista: Vista) =>
  vista === 'todo' || (vista === 'apagadas' ? !c.activa : c.activa && c.usoGastos != null)

const ID_PESTANAS = 'plan-cuentas'

/** Lo que no aporta en el renglón: el Excel lo repite en las cuentas que no van al resultado. */
const SIN_TABLERO = new Set(['No va al resultado', '—'])

/** La descripción de un rubro o categoría. Si el Excel no la traía, la propuso el sistema y se marca. */
function Descripcion({ c, className }: { c: CuentaPlan; className: string }) {
  if (!c.incluye) return null
  return (
    <p className={className}>
      {c.incluye}
      {c.incluyePropuesto && (
        <span className="ml-1.5 whitespace-nowrap rounded-md border border-border px-1.5 text-2xs font-semibold text-muted" title="El plan de Nico no traía este texto: lo propusimos y falta que lo confirme.">
          Propuesto
        </span>
      )}
    </p>
  )
}

function UsoBadge({ c }: { c: CuentaPlan }) {
  if (!c.usoGastos) return null
  const clase = c.usoGastos === 'gasto' ? 'border-accent/40 text-text' : 'border-border text-muted'
  return (
    <span className={`whitespace-nowrap rounded-md border px-1.5 text-2xs font-semibold ${clase}`}>
      {ETIQUETA_USO[c.usoGastos]}
    </span>
  )
}

function Tablero({ c }: { c: CuentaPlan }) {
  const fab = c.tableroFabrica && !SIN_TABLERO.has(c.tableroFabrica) ? c.tableroFabrica : null
  const loc = c.tableroLocales && !SIN_TABLERO.has(c.tableroLocales) ? c.tableroLocales : null
  if (!fab && !loc) return null
  if (fab === loc) return <p className="text-2xs text-muted">Tablero: {fab}</p>
  return (
    <p className="text-2xs text-muted">
      Tablero:{fab && <> fábrica y administración → {fab}</>}{fab && loc && ' ·'}{loc && <> locales → {loc}</>}
    </p>
  )
}

function Cuenta({ c, ruta, onEditar }: { c: CuentaPlan; ruta?: string[]; onEditar?: (c: CuentaPlan) => void }) {
  const contenido = (
    <>
      <div className="flex flex-wrap items-baseline gap-x-2 gap-y-1">
        <span className="font-mono text-xs tabular-nums text-muted">{c.codigo}</span>
        <span className="min-w-0 font-medium text-text">{c.nombre}</span>
        <UsoBadge c={c} />
        {!c.activa && <span className="whitespace-nowrap rounded-md bg-surface2 px-1.5 text-2xs font-semibold text-muted">Apagada</span>}
      </div>
      {ruta && ruta.length > 0 && <p className="text-xs text-muted">{ruta.join(' › ')}</p>}
      {c.incluye && <p className="text-sm text-muted">{c.incluye}</p>}
      <Tablero c={c} />
    </>
  )
  if (!onEditar) return <li className="space-y-1 px-4 py-3">{contenido}</li>
  return (
    <li>
      <button type="button" onClick={() => onEditar(c)} className="block w-full space-y-1 px-4 py-3 text-left transition-colors hover:bg-surface2 focus-visible:bg-surface2">
        {contenido}
      </button>
    </li>
  )
}

const botonChico = 'presionable inline-flex min-h-11 items-center gap-1 rounded-xl px-3 text-xs font-semibold text-text hover:bg-surface2'

export default function PlanCuentasClient({ plan, error, edicion }: { plan: CuentaPlan[]; error: boolean; edicion: Edicion | null }) {
  const [q, setQ] = useState('')
  const [vistaElegida, setVista] = useState<Vista>('todo')
  const [pestana, setPestana] = useState('cuentas')
  const [editando, setEditando] = useState<CuentaPlan | null>(null)
  // null = cerrado; en null = sin categoría elegida.
  const [agregando, setAgregando] = useState<{ en: string | null } | null>(null)
  const onEditar = edicion ? setEditando : undefined

  const nombres = useMemo(() => new Map(plan.map(c => [c.codigo, c.nombre])), [plan])
  const nombreDe = (codigo: string) => nombres.get(codigo) ?? codigo
  // Las compras a la fábrica las maneja el sistema: ahí no se agregan cuentas.
  const internas = useMemo(() => new Set(plan.filter(c => c.usoGastos === 'compra_interna').map(c => c.padre)), [plan])
  const hayApagadas = plan.some(c => !c.activa)
  // Al encender la última apagada, el filtro desaparece.
  const vista = vistaElegida === 'apagadas' && !hayApagadas ? 'todo' : vistaElegida
  const vistas = hayApagadas ? [...VISTAS, { value: 'apagadas' as const, label: 'Apagadas' }] : VISTAS

  const visibles = useMemo(
    () => plan.filter(c => !c.imputable || enVista(c, vista)),
    [plan, vista],
  )
  const hijos = useMemo(() => {
    const m = new Map<string | null, CuentaPlan[]>()
    for (const c of visibles) m.set(c.padre, [...(m.get(c.padre) ?? []), c])
    return m
  }, [visibles])

  // Cuántas cuentas imputables cuelgan de cada nodo (para esconder ramas vacías).
  const cuenta = useMemo(() => {
    const n = new Map<string, number>()
    const contar = (c: CuentaPlan): number => {
      const total = c.imputable ? 1 : (hijos.get(c.codigo) ?? []).reduce((s, h) => s + contar(h), 0)
      n.set(c.codigo, total)
      return total
    }
    for (const t of hijos.get(null) ?? []) contar(t)
    return n
  }, [hijos])

  const buscando = q.trim() !== ''
  const resultados = useMemo(
    () => (buscando ? buscarCuentas(visibles.filter(c => c.imputable), q) : []),
    [buscando, visibles, q],
  )
  // Quien edita ve también las categorías vacías: si no, una recién agregada no aparecería.
  const conHijos = (codigo: string) => (hijos.get(codigo) ?? []).filter(h => (cuenta.get(h.codigo) ?? 0) > 0 || (edicion != null && vista === 'todo'))

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconListTree}
        titulo="Plan de cuentas"
        descripcion={edicion
          ? 'Las cuentas con las que se clasifica cada gasto. Tocá una para cambiarla.'
          : 'Las cuentas con las que se clasifica cada gasto y cuándo se usa cada una.'}
        acciones={<>
          <AyudaLink seccion="plan-cuentas" ancla={edicion ? 'cambiar' : undefined} />
          {edicion && !error && (
            <button type="button" onClick={() => setAgregando({ en: null })} className={botonPrimario}><IconPlus size={18} aria-hidden /> Agregar cuenta</button>
          )}
        </>}
      />

      {edicion && !error && (
        <Pestanas idBase={ID_PESTANAS} etiqueta="Plan de cuentas" activa={pestana} onCambiar={setPestana}
          items={[{ id: 'cuentas', label: 'Cuentas' }, { id: 'lineas', label: 'Resumen por local' }, { id: 'historial', label: 'Historial' }]} />
      )}

      {edicion && pestana === 'lineas' && (
        <div {...panelDe(ID_PESTANAS, 'lineas')}><LineasResumen lineas={edicion.lineas} plan={plan} /></div>
      )}

      {edicion && pestana === 'historial' && (
        <div {...panelDe(ID_PESTANAS, 'historial')}>
          {edicion.cambios == null ? (
            <EmptyState icono={IconHistory} titulo="No se pudo traer el historial" descripcion="Recargá la página. Si sigue sin aparecer, avisanos." />
          ) : edicion.cambios.length === 0 ? (
            <EmptyState icono={IconHistory} titulo="Todavía no hay cambios" descripcion="Acá queda quién cambió cada cuenta y cuándo, con la opción de deshacerlo." />
          ) : (
            <div className="overflow-hidden rounded-2xl border border-border bg-surface"><HistorialPlan cambios={edicion.cambios} nombreDe={nombreDe} /></div>
          )}
        </div>
      )}

      {pestana === 'cuentas' && <div {...(edicion && !error ? panelDe(ID_PESTANAS, 'cuentas') : {})} className="space-y-6">
      <div className="space-y-3">
        <SearchInput value={q} onChange={setQ} placeholder="Buscar: luz, alquiler, sueldos, 5.3.01…" />
        <ChipGroup opciones={vistas} value={vista} onChange={setVista} />
      </div>

      {error ? (
        <EmptyState icono={IconListTree} titulo="No se pudo traer el plan de cuentas" descripcion="Recargá la página. Si sigue sin aparecer, avisanos." />
      ) : buscando ? (
        resultados.length === 0 ? (
          <EmptyState icono={IconListTree} titulo="Ninguna cuenta coincide" descripcion="Probá con otra palabra o con parte del código." />
        ) : (
          <section className="space-y-2" aria-label="Resultados de la búsqueda">
            <p className="text-sm text-muted">{resultados.length === 1 ? '1 cuenta' : `${resultados.length} cuentas`}</p>
            <ul className="divide-y divide-border overflow-hidden rounded-2xl border border-border bg-surface">
              {resultados.map(c => <Cuenta key={c.codigo} c={c} ruta={rutaDe(plan, c.codigo)} onEditar={onEditar} />)}
            </ul>
          </section>
        )
      ) : (
        (hijos.get(null) ?? []).filter(t => (cuenta.get(t.codigo) ?? 0) > 0).map(tipo => (
          <section key={tipo.codigo} className="space-y-2" aria-labelledby={`tipo-${tipo.codigo}`}>
            <div className="flex items-baseline justify-between gap-3">
              <h2 id={`tipo-${tipo.codigo}`} className="text-sm font-semibold uppercase tracking-wide text-text">
                <span className="font-mono text-muted">{tipo.codigo}</span> {tipo.nombre}
              </h2>
              <span className="text-xs text-muted">{cuenta.get(tipo.codigo) === 1 ? '1 cuenta' : `${cuenta.get(tipo.codigo)} cuentas`}</span>
            </div>
            <Descripcion c={tipo} className="text-sm text-muted" />
            <div className="space-y-2">
              {conHijos(tipo.codigo).map(rubro => (
                <details key={rubro.codigo} className="group overflow-hidden rounded-2xl border border-border bg-surface">
                  <summary className="presionable flex min-h-11 cursor-pointer list-none items-center gap-2 px-4 py-2 hover:bg-surface2 [&::-webkit-details-marker]:hidden">
                    <IconChevronRight size={16} className="shrink-0 text-muted transition-transform group-open:rotate-90" aria-hidden />
                    <span className="font-mono text-xs tabular-nums text-muted">{rubro.codigo}</span>
                    <span className="min-w-0 flex-1 font-semibold text-text">{rubro.nombre}</span>
                    <span className="whitespace-nowrap text-xs text-muted">{cuenta.get(rubro.codigo)}</span>
                  </summary>
                  <Descripcion c={rubro} className="border-t border-border px-4 py-2 text-sm text-muted" />
                  {onEditar && (
                    <div className="border-t border-border px-1">
                      <button type="button" onClick={() => onEditar(rubro)} className={botonChico}>Editar el rubro</button>
                    </div>
                  )}
                  {conHijos(rubro.codigo).map(cat => (
                    <div key={cat.codigo} className="border-t border-border">
                      <div className="space-y-0.5 bg-surface2/60 px-4 py-2">
                        <h3 className="text-xs font-semibold text-muted">
                          <span className="font-mono tabular-nums">{cat.codigo}</span> {cat.nombre}
                        </h3>
                        <Descripcion c={cat} className="text-xs text-muted" />
                        {onEditar && (
                          <div className="-mx-3 flex flex-wrap">
                            <button type="button" onClick={() => onEditar(cat)} aria-label={`Editar la categoría ${cat.nombre}`} className={botonChico}>Editar la categoría</button>
                            {!internas.has(cat.codigo) && (
                              <button type="button" onClick={() => setAgregando({ en: cat.codigo })} aria-label={`Agregar una cuenta en ${cat.nombre}`} className={botonChico}>
                                <IconPlus size={14} aria-hidden /> Agregar acá
                              </button>
                            )}
                          </div>
                        )}
                      </div>
                      <ul className="divide-y divide-border">
                        {conHijos(cat.codigo).map(c => <Cuenta key={c.codigo} c={c} onEditar={onEditar} />)}
                        {conHijos(cat.codigo).length === 0 && <li className="px-4 py-3 text-sm text-muted">Todavía no tiene cuentas.</li>}
                      </ul>
                    </div>
                  ))}
                </details>
              ))}
            </div>
          </section>
        ))
      )}
      </div>}

      {edicion && editando && <EditarCuenta key={editando.codigo} cuenta={editando} plan={plan} lineas={edicion.lineas} nombreDe={nombreDe} onCerrar={() => setEditando(null)} />}
      {edicion && agregando && <AgregarCuenta plan={plan} lineas={edicion.lineas} en={agregando.en} onCerrar={() => setAgregando(null)} />}
    </div>
  )
}
