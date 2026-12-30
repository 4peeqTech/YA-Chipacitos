'use client'

import { IconAlertTriangle } from '@tabler/icons-react'
import SelectBuscador, { type OpcionSelect } from '@/components/ui/SelectBuscador'
import { Field, controlClass } from '@/components/ui/Field'
import { sinAcentos, type CuentaPlan } from '@/lib/gastos/plan'
import { opcionesLinea, type LineaResumen } from '@/lib/gastos/planEditar'

export const botonPrimario = 'presionable inline-flex min-h-11 items-center justify-center gap-2 rounded-xl bg-accent px-4 text-sm font-bold text-black hover:opacity-90 disabled:opacity-50'
export const botonSecundario = 'presionable inline-flex min-h-11 items-center justify-center gap-2 rounded-xl border border-border px-4 text-sm font-medium text-text hover:bg-surface2 disabled:opacity-50'

/** Busca sin acentos en el nombre, el número y el rubro. */
function filtrar(opciones: OpcionSelect[], q: string): OpcionSelect[] {
  const palabras = sinAcentos(q).split(/\s+/).filter(Boolean)
  return opciones.filter(o => { const t = sinAcentos(`${o.label} ${o.detalle ?? ''} ${o.grupo ?? ''}`); return palabras.every(p => t.includes(p)) })
}

export function CamposTexto({ nombre, incluye, onNombre, onIncluye, disabled }: {
  nombre: string; incluye: string; onNombre: (v: string) => void; onIncluye: (v: string) => void; disabled: boolean
}) {
  return (
    <>
      <Field label="Nombre" obligatorio>
        <input aria-label="Nombre" value={nombre} onChange={e => onNombre(e.target.value)} maxLength={80} disabled={disabled} className={`${controlClass} min-h-11`} />
      </Field>
      <Field label="Qué entra acá">
        <textarea aria-label="Qué entra acá" value={incluye} onChange={e => onIncluye(e.target.value)} maxLength={500} rows={3} disabled={disabled}
          placeholder="Por ejemplo: boletas de luz de los locales" className={controlClass} />
      </Field>
      <p className="-mt-2 text-xs text-muted">Lo ve quien carga un gasto, para saber si va en esta cuenta.</p>
    </>
  )
}

/** En qué línea del Resumen por local cae la cuenta, según de quién sea el gasto. */
export function CamposLinea({ lineas, locales, fabrica, onLocales, onFabrica, disabled }: {
  lineas: LineaResumen[]; locales: string; fabrica: string; onLocales: (v: string) => void; onFabrica: (v: string) => void; disabled: boolean
}) {
  return (
    <div className="grid gap-4 sm:grid-cols-2">
      <Field label="En el Resumen de los locales" obligatorio>
        <SelectBuscador ariaLabel="En el Resumen de los locales" opciones={opcionesLinea(lineas, 'locales')} value={locales} onChange={onLocales}
          filtrar={filtrar} opcionVacia={false} placeholderVacio="Elegí la línea…" disabled={disabled} />
      </Field>
      <Field label="En el Resumen de la fábrica" obligatorio>
        <SelectBuscador ariaLabel="En el Resumen de la fábrica" opciones={opcionesLinea(lineas, 'fabrica')} value={fabrica} onChange={onFabrica}
          filtrar={filtrar} opcionVacia={false} placeholderVacio="Elegí la línea…" disabled={disabled} />
      </Field>
    </div>
  )
}

/** Los rubros o las categorías donde puede ir algo nuevo. Las compras a la fábrica las maneja el sistema. */
export function CampoGrupo({ plan, nivel, value, onChange, excluir, disabled }: {
  plan: CuentaPlan[]; nivel: 2 | 3; value: string; onChange: (codigo: string) => void; excluir?: string | null; disabled: boolean
}) {
  const internas = new Set(plan.filter(c => c.usoGastos === 'compra_interna').map(c => c.padre))
  const nombre = new Map(plan.map(c => [c.codigo, c.nombre]))
  const opciones = plan.filter(c => c.nivel === nivel && !internas.has(c.codigo) && c.codigo !== excluir).map(c => {
    const grande = c.codigo.split('.')[0]
    return {
      value: c.codigo, label: c.nombre, detalle: c.codigo,
      grupo: nivel === 3 ? `${nombre.get(grande) ?? grande} · ${nombre.get(c.padre ?? '') ?? ''}` : nombre.get(grande) ?? grande,
    }
  })
  const etiqueta = nivel === 3 ? 'Categoría' : 'Rubro'
  return (
    <Field label={etiqueta} obligatorio>
      <SelectBuscador ariaLabel={etiqueta} opciones={opciones} value={value} onChange={onChange} filtrar={filtrar} opcionVacia={false}
        placeholderVacio={nivel === 3 ? 'Elegí la categoría…' : 'Elegí el rubro…'} disabled={disabled} altoLista="max-h-72" />
    </Field>
  )
}

export function Aviso({ children }: { children: React.ReactNode }) {
  return (
    <p className="flex items-start gap-2 rounded-xl border border-border bg-surface2 px-3 py-2 text-sm text-text">
      <IconAlertTriangle size={18} className="mt-0.5 shrink-0 text-accent-fg" aria-hidden />
      <span>{children}</span>
    </p>
  )
}
