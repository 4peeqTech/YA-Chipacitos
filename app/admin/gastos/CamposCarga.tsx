'use client'

// Bloques de la carga del gasto que agrega G3 (Gastos y pagos): proveedor con
// alta rápida, comprobante con desglose de IVA, período, reparto entre unidades
// y vencimientos. Las reglas viven en lib/gastos/carga.ts y en gastos_guardar.

import { useState, useTransition } from 'react'
import { IconPlus, IconTrash, IconUserPlus } from '@tabler/icons-react'
import CampoImporte from '@/components/ui/CampoImporte'
import InputNumero from '@/components/ui/InputNumero'
import DatePicker from '@/components/ui/DatePicker'
import SelectBuscador, { type OpcionSelect } from '@/components/ui/SelectBuscador'
import { ChipGroup } from '@/components/ui/Chip'
import { Field, controlClass } from '@/components/ui/Field'
import { Puntos } from '@/components/ui/Cargando'
import { formatearMonedaExacta } from '@/lib/formato'
import { cuitValido } from '@/lib/cuit'
import type { CuentaPlan } from '@/lib/gastos/plan'
import type { ProveedorGasto } from '@/lib/gastos/modelo'
import {
  MAX_VENCIMIENTOS, TIPOS_COMPROBANTE, conDesglose, conNumero, cuotasIguales, faltaParaCuota, importeDePorcentaje, ivaDe,
  periodoDe, porcentajeDeImporte, sumaDesglose, sumaReparto, sumarDias,
  type Desglose, type LineaReparto, type ModoReparto, type TipoComprobante, type Vencimiento,
} from '@/lib/gastos/carga'
import CampoCuenta from './CampoCuenta'
import { altaRapidaProveedor } from './acciones'

const botonTexto = 'presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl px-3 text-sm font-medium text-text hover:bg-surface2 disabled:opacity-50'
const r2 = (n: number) => Math.round(n * 100) / 100
const estadoSuma = (ok: boolean) => (ok ? 'text-success' : 'text-warning')

// ---------------------------------------------------------------------------
// Proveedor
// ---------------------------------------------------------------------------

export function CampoProveedor({
  proveedores, value, proveedorActual, onElegir, sinProveedor, motivo, onSinProveedor, onMotivo, cuentas, invalido, disabled,
  permitirSinProveedor = true, nombreInicial = '',
}: {
  proveedores: ProveedorGasto[]
  value: string
  /** El del gasto, aunque esté archivado (si no, se vería vacío). */
  proveedorActual: string
  onElegir: (p: ProveedorGasto | null) => void
  sinProveedor: boolean
  motivo: string
  onSinProveedor: (v: boolean) => void
  onMotivo: (v: string) => void
  cuentas: CuentaPlan[]
  invalido: boolean
  disabled: boolean
  /** Un gasto que se repite siempre lleva proveedor. */
  permitirSinProveedor?: boolean
  /** Con qué nombre arranca el alta (Clasificar Fudo: el que viene de Fudo). */
  nombreInicial?: string
}) {
  const [alta, setAlta] = useState(false)
  const [nombre, setNombre] = useState(nombreInicial)
  const [cuit, setCuit] = useState('')
  // 22-12 (Nico): un empleado se da de alta como «nómina», sin CUIT obligatorio.
  const [tipo, setTipo] = useState<'proveedor' | 'nomina'>('proveedor')
  const [cuenta, setCuenta] = useState('')
  const [error, setError] = useState('')
  const [pendiente, startTransition] = useTransition()

  const opciones: OpcionSelect[] = proveedores
    .filter(p => p.estado === 'activo' || p.id === proveedorActual)
    .map(p => ({ value: p.id, label: p.estado === 'activo' ? p.nombre : `${p.nombre} (archivado)` }))

  function darDeAlta() {
    if (!nombre.trim()) { setError('Falta el nombre.'); return }
    if ((tipo === 'proveedor' || cuit.trim()) && !cuitValido(cuit)) { setError('El CUIT no es válido: son 11 números.'); return }
    setError('')
    startTransition(async () => {
      const r = await altaRapidaProveedor({ nombre, cuit, cuenta: cuenta || null, tipo })
      if (!r.ok) { setError(r.error); return }
      onElegir({ id: r.data.id, nombre: r.data.nombre, estado: 'activo', cuenta: r.data.cuenta, plazo_dias: null, plazos_cuotas: null })
      setAlta(false); setNombre(nombreInicial); setCuit(''); setCuenta(''); setTipo('proveedor')
    })
  }

  return (
    <div className="space-y-2">
      {!sinProveedor && (
        <div className="flex items-start gap-2">
          <div className="min-w-0 flex-1">
            <SelectBuscador
              value={value}
              onChange={id => onElegir(proveedores.find(p => p.id === id) ?? null)}
              opciones={opciones}
              placeholderVacio="Elegí el proveedor…"
              ariaLabel="Proveedor"
              invalido={invalido}
              disabled={disabled}
            />
          </div>
          <button type="button" onClick={() => setAlta(v => !v)} disabled={disabled} className={botonTexto} aria-expanded={alta}>
            <IconUserPlus size={16} aria-hidden /> <span className="hidden sm:inline">Dar de alta</span><span className="sr-only sm:hidden">Dar de alta un proveedor</span>
          </button>
        </div>
      )}
      {alta && !sinProveedor && !disabled && (
        <div className="space-y-3 rounded-xl border border-border bg-surface2 p-3">
          <ChipGroup opciones={[{ value: 'proveedor' as const, label: 'Proveedor' }, { value: 'nomina' as const, label: 'Empleado (nómina)' }]}
            value={tipo} onChange={setTipo} />
          <div className="grid gap-3 sm:grid-cols-2">
            <label className="block text-sm">
              <span className="mb-1 block text-xs font-semibold text-muted">Nombre</span>
              <input value={nombre} onChange={e => setNombre(e.target.value)} maxLength={120} className={`${controlClass} min-h-11`} />
            </label>
            <label className="block text-sm">
              <span className="mb-1 block text-xs font-semibold text-muted">{tipo === 'nomina' ? 'CUIL (opcional)' : 'CUIT'}</span>
              <input value={cuit} onChange={e => setCuit(e.target.value)} inputMode="numeric" placeholder="30-12345678-9" className={`${controlClass} min-h-11`} />
            </label>
          </div>
          <div>
            <span className="mb-1 block text-xs font-semibold text-muted">Cuenta por defecto (opcional)</span>
            <CampoCuenta cuentas={cuentas} value={cuenta} onChange={setCuenta} permitirVacio />
          </div>
          {error && <p role="alert" className="text-sm text-brand-red">{error}</p>}
          <div className="flex flex-wrap items-center gap-2">
            <button type="button" onClick={darDeAlta} disabled={pendiente}
              className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-semibold text-black disabled:opacity-50">
              {pendiente ? <Puntos /> : <IconPlus size={16} aria-hidden />} Dar de alta y elegir
            </button>
            <button type="button" onClick={() => setAlta(false)} disabled={pendiente} className={botonTexto}>Cancelar</button>
            <span className="text-xs text-muted">{tipo === 'nomina' ? 'No aparece en Compras.' : 'Queda «a revisar» en Proveedores.'}</span>
          </div>
        </div>
      )}
      {permitirSinProveedor && <label className="flex min-h-11 cursor-pointer items-center gap-2 text-sm text-text">
        <input type="checkbox" className="size-4 accent-accent" checked={sinProveedor} disabled={disabled}
          onChange={e => onSinProveedor(e.target.checked)} />
        Sin proveedor (por ejemplo, una compra en efectivo sin ticket)
      </label>}
      {sinProveedor && (
        <input
          aria-label="Por qué no hay proveedor"
          value={motivo}
          onChange={e => onMotivo(e.target.value)}
          maxLength={300}
          placeholder="Contá por qué no hay proveedor"
          className={`${controlClass} min-h-11 ${invalido ? 'border-brand-red' : ''}`}
        />
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// Comprobante y desglose
// ---------------------------------------------------------------------------

const CAMPOS_DESGLOSE: { clave: keyof Desglose; label: string }[] = [
  { clave: 'neto', label: 'Neto' },
  { clave: 'iva21', label: 'IVA 21 %' },
  { clave: 'iva105', label: 'IVA 10,5 %' },
  { clave: 'iva27', label: 'IVA 27 %' },
  { clave: 'percepIva', label: 'Percepción IVA' },
  { clave: 'percepIibb', label: 'Percepción IIBB' },
  { clave: 'otros', label: 'Otros impuestos' },
]

export function SeccionComprobante({
  tipo, numero, motivo, desglose, monto, onCambio, invalido, desgloseInvalido, desgloseObligatorio = false, ncBloqueada = false,
}: {
  tipo: TipoComprobante | ''
  numero: string
  motivo: string
  desglose: Desglose
  monto: number | null
  onCambio: (c: { comprobanteTipo?: TipoComprobante; comprobanteNumero?: string; comprobanteMotivo?: string; desglose?: Desglose }) => void
  invalido: boolean
  desgloseInvalido: boolean
  /** 21-12: comprobante solo para el crédito fiscal: el neto y el IVA son lo que suma, así que van siempre. */
  desgloseObligatorio?: boolean
  /** El gasto tiene pagos: no se puede pasar a nota de crédito. */
  ncBloqueada?: boolean
}) {
  const suma = sumaDesglose(desglose)
  const hayDesglose = desglose.neto != null
  const cuadra = monto != null && suma === Math.round(monto * 100) / 100
  return (
    <div className="space-y-3">
      <Field label="Comprobante" obligatorio
        ayuda={ncBloqueada ? 'Tiene pagos: para pasarlo a nota de crédito, anulá los pagos primero.' : undefined}>
        <ChipGroup<TipoComprobante>
          opciones={TIPOS_COMPROBANTE.map(t => ({ value: t.valor, label: t.label, disabled: ncBloqueada && t.valor === 'NC' }))}
          value={tipo as TipoComprobante} onChange={t => onCambio({ comprobanteTipo: t })} />
      </Field>
      {conNumero(tipo) && (
        <Field label="Número" obligatorio ayuda="Con el punto de venta: 0001-00001234. Se busca por número en el listado.">
          <input aria-label="Número del comprobante" value={numero} onChange={e => onCambio({ comprobanteNumero: e.target.value })}
            inputMode="numeric" placeholder="0001-00001234" className={`${controlClass} min-h-11 ${invalido ? 'border-brand-red' : ''}`} />
        </Field>
      )}
      {tipo === 'ticket' && (
        <Field label="Número (opcional)">
          <input aria-label="Número del ticket" value={numero} onChange={e => onCambio({ comprobanteNumero: e.target.value })}
            inputMode="numeric" className={`${controlClass} min-h-11`} />
        </Field>
      )}
      {tipo === 'sin_factura' && (
        <Field label="Por qué no hay factura" ayuda="Opcional.">
          <input aria-label="Por qué no hay factura" value={motivo} onChange={e => onCambio({ comprobanteMotivo: e.target.value })}
            maxLength={300} placeholder="Por ejemplo: F.931, compra en la feria" className={`${controlClass} min-h-11 ${invalido ? 'border-brand-red' : ''}`} />
        </Field>
      )}
      {conDesglose(tipo) && (
        <details className={`rounded-xl border ${desgloseInvalido ? 'border-brand-red' : 'border-border'}`} open={hayDesglose || desgloseObligatorio}>
          <summary className="presionable flex min-h-11 cursor-pointer list-none items-center justify-between gap-2 px-3 text-sm font-semibold text-text">
            Neto, IVA e impuestos
            <span className="text-xs font-normal text-muted">{hayDesglose ? `Suma ${formatearMonedaExacta(suma)}` : desgloseObligatorio ? 'Obligatorio · es lo que suma en la posición de IVA' : 'Opcional · con esto el gasto de una unidad RI suma sin IVA'}</span>
          </summary>
          <div className="space-y-3 border-t border-border p-3">
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-4">
              {CAMPOS_DESGLOSE.map(c => (
                <label key={c.clave} className="block min-w-0 text-sm">
                  <span className="mb-1 block text-xs font-semibold text-muted">{c.label}</span>
                  <CampoImporte value={desglose[c.clave]} ariaLabel={c.label}
                    onChange={v => onCambio({ desglose: { ...desglose, [c.clave]: v } })}
                    className={`${controlClass} min-h-11 text-right tabular-nums ${desgloseInvalido ? 'border-brand-red' : ''}`} />
                </label>
              ))}
            </div>
            <div className="flex flex-wrap items-center gap-2 text-xs">
              {desglose.neto != null && (
                <button type="button" className={botonTexto}
                  onClick={() => onCambio({ desglose: { ...desglose, iva21: ivaDe(desglose.neto ?? 0, 21) } })}>
                  Calcular IVA 21 %
                </button>
              )}
              {hayDesglose && monto != null && (
                <span className={estadoSuma(cuadra)}>
                  {cuadra ? 'Suma igual al monto.' : `Suma ${formatearMonedaExacta(suma)}: el monto es ${formatearMonedaExacta(monto)}.`}
                </span>
              )}
              <span className="text-muted">Las percepciones son crédito fiscal: no suman al costo.</span>
            </div>
          </div>
        </details>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// Período
// ---------------------------------------------------------------------------

const MESES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']

export function CampoPeriodo({ periodo, fecha, onCambio, invalido }: {
  periodo: string; fecha: string; onCambio: (p: string) => void; invalido: boolean
}) {
  // Mes y año propios (no el control del navegador): en Safari de Mac se ve como texto y en otros idiomas en inglés.
  const valor = periodo || periodoDe(fecha)
  const [anio, mes] = valor ? valor.split('-').map(Number) : [new Date().getFullYear(), new Date().getMonth() + 1]
  const base = Number((fecha || valor).slice(0, 4)) || anio
  const anios = Array.from({ length: 4 }, (_, i) => base - 2 + i)
  if (!anios.includes(anio)) anios.push(anio)
  const elegir = (a: number, m: number) => {
    const p = `${a}-${String(m).padStart(2, '0')}`
    onCambio(p === periodoDe(fecha) ? '' : p)
  }
  return (
    <Field label="Período" ayuda="El mes al que corresponde el gasto. Por defecto, el de la factura: la luz de octubre pagada en noviembre va en octubre.">
      <div className="flex gap-2">
        <select aria-label="Mes del período" value={mes} onChange={e => elegir(anio, Number(e.target.value))}
          className={`${controlClass} min-h-11 min-w-0 flex-1 ${invalido ? 'border-brand-red' : ''}`}>
          {MESES.map((m, i) => <option key={m} value={i + 1}>{m[0].toUpperCase() + m.slice(1)}</option>)}
        </select>
        <select aria-label="Año del período" value={anio} onChange={e => elegir(Number(e.target.value), mes)}
          className={`${controlClass} min-h-11 max-w-28 shrink-0 ${invalido ? 'border-brand-red' : ''}`}>
          {anios.sort((x, y) => x - y).map(a => <option key={a} value={a}>{a}</option>)}
        </select>
      </div>
    </Field>
  )
}

// ---------------------------------------------------------------------------
// Reparto entre unidades
// ---------------------------------------------------------------------------

export function SeccionReparto({
  repartir, modo, lineas, monto, local, unidades, onCambio, invalido,
}: {
  repartir: boolean
  modo: ModoReparto
  lineas: LineaReparto[]
  monto: number | null
  local: string
  unidades: string[]
  onCambio: (c: { repartir?: boolean; repartoModo?: ModoReparto; reparto?: LineaReparto[] }) => void
  invalido: boolean
}) {
  const suma = sumaReparto(lineas)
  const objetivo = modo === 'porcentaje' ? 100 : monto ?? 0
  const cuadra = Math.abs(suma - objetivo) < 0.001
  const cambiarLinea = (i: number, l: Partial<LineaReparto>) => onCambio({ reparto: lineas.map((x, j) => (j === i ? { ...x, ...l } : x)) })
  return (
    <div className="space-y-2">
      <label className="flex min-h-11 cursor-pointer items-center gap-2 text-sm text-text">
        <input type="checkbox" className="size-4 accent-accent" checked={repartir}
          onChange={e => onCambio({
            repartir: e.target.checked,
            reparto: e.target.checked && lineas.length === 0 ? [{ unidad: local, valor: null }, { unidad: '', valor: null }] : lineas,
          })} />
        Repartir entre unidades (F.931, sindicato, servicios compartidos)
      </label>
      {repartir && (
        <div className={`space-y-3 rounded-xl border p-3 ${invalido ? 'border-brand-red' : 'border-border'}`}>
          <ChipGroup<ModoReparto> opciones={[{ value: 'porcentaje', label: 'En %' }, { value: 'importe', label: 'En $' }]}
            value={modo} onChange={m => onCambio({ repartoModo: m, reparto: lineas.map(l => ({ ...l, valor: null })) })} />
          <ul className="space-y-2">
            {lineas.map((l, i) => (
              <li key={i} className="flex items-center gap-2">
                <select aria-label={`Unidad ${i + 1}`} value={l.unidad} onChange={e => cambiarLinea(i, { unidad: e.target.value })}
                  className={`${controlClass} min-h-11 min-w-0 flex-1`}>
                  <option value="">Elegí la unidad…</option>
                  {unidades.map(u => <option key={u} value={u}>{u}</option>)}
                </select>
                <div className="w-28 shrink-0 sm:w-36">
                  {modo === 'porcentaje' ? (
                    <InputNumero value={l.valor} onChange={v => cambiarLinea(i, { valor: v })} placeholder="%"
                      ariaLabel={`Porcentaje de ${l.unidad || `la unidad ${i + 1}`}`} className={`${controlClass} min-h-11 text-right tabular-nums`} />
                  ) : (
                    <CampoImporte value={l.valor} onChange={v => cambiarLinea(i, { valor: v })} placeholder="$"
                      ariaLabel={`Importe de ${l.unidad || `la unidad ${i + 1}`}`} className={`${controlClass} min-h-11 text-right tabular-nums`} />
                  )}
                </div>
                <button type="button" onClick={() => onCambio({ reparto: lineas.filter((_, j) => j !== i) })}
                  className="presionable flex size-11 shrink-0 items-center justify-center rounded-xl hover:bg-surface2" aria-label={`Quitar ${l.unidad || `la línea ${i + 1}`}`}>
                  <IconTrash size={16} className="text-muted" aria-hidden />
                </button>
              </li>
            ))}
          </ul>
          <div className="flex flex-wrap items-center gap-2 text-xs">
            <button type="button" className={botonTexto} onClick={() => onCambio({ reparto: [...lineas, { unidad: '', valor: null }] })}>
              <IconPlus size={15} aria-hidden /> Agregar unidad
            </button>
            <span className={estadoSuma(cuadra)}>
              {modo === 'porcentaje'
                ? `Suma ${suma} % de 100 %.`
                : `Suma ${formatearMonedaExacta(suma)} de ${formatearMonedaExacta(monto ?? 0)}.`}
            </span>
          </div>
        </div>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------
// Vencimientos
// ---------------------------------------------------------------------------

export function SeccionVencimientos({
  vencimientos, fecha, monto, onCambio, invalido,
}: {
  vencimientos: Vencimiento[]
  fecha: string
  monto: number | null
  onCambio: (v: Vencimiento[]) => void
  invalido: boolean
}) {
  // En % solo cambia cómo se escribe: lo que se guarda siempre es el importe.
  const [enPorcentaje, setEnPorcentaje] = useState(false)
  const [cantidad, setCantidad] = useState<number | null>(3)
  const [cadaDias, setCadaDias] = useState<number | null>(30)
  const [primeraElegida, setPrimeraElegida] = useState('')

  const varios = vencimientos.length > 1
  const suma = r2(vencimientos.reduce((s, v) => s + (v.importe ?? 0), 0))
  const diferencia = monto == null ? null : r2(monto - suma)
  const conMonto = monto != null && monto > 0
  const cambiar = (i: number, v: Partial<Vencimiento>) => onCambio(vencimientos.map((x, j) => (j === i ? { ...x, ...v } : x)))
  // Al quedar uno solo, su importe no se ve: vuelve a ser el total.
  const quitar = (i: number) => {
    const quedan = vencimientos.filter((_, j) => j !== i)
    onCambio(quedan.length === 1 ? [{ ...quedan[0], importe: monto }] : quedan)
  }

  if (!varios) {
    return (
      <Field label="Vence" ayuda="Lo propone el plazo del proveedor. Si se paga en cuotas, partilo.">
        <div className="flex items-start gap-2">
          <div className="min-w-0 flex-1">
            <DatePicker ariaLabel="Fecha de vencimiento del gasto" value={vencimientos[0]?.fecha ?? ''} min={fecha || undefined} limpiable
              placeholder="Sin vencimiento" onChange={f => cambiar(0, { fecha: f })}
              className={`${controlClass} min-h-11 ${invalido ? 'border-brand-red' : ''}`} />
          </div>
          <button type="button" className={botonTexto}
            onClick={() => onCambio([{ fecha: vencimientos[0]?.fecha ?? '', importe: null }, { fecha: '', importe: null }])}>
            <IconPlus size={15} aria-hidden /> Partir en cuotas
          </button>
        </div>
      </Field>
    )
  }

  const primera = primeraElegida || vencimientos[0].fecha || (fecha ? sumarDias(fecha, cadaDias || 30) : '')
  const iguales = cuotasIguales(monto, cantidad, primera, cadaDias)
  const etiqueta = 'mb-1 block text-xs font-semibold text-muted'
  return (
    <Field label="Vencimientos" obligatorio>
      <div className={`space-y-3 rounded-xl border p-3 ${invalido ? 'border-brand-red' : 'border-border'}`}>
        <div role="group" aria-label="Cuotas iguales" className="grid grid-cols-2 items-end gap-2 border-b border-border pb-3 sm:grid-cols-[5rem_6rem_minmax(0,1fr)_auto]">
          <label className="block min-w-0">
            <span className={etiqueta}>Cuotas</span>
            <InputNumero enteros value={cantidad} onChange={setCantidad} ariaLabel="Cantidad de cuotas iguales" className={`${controlClass} min-h-11 text-right tabular-nums`} />
          </label>
          <label className="block min-w-0">
            <span className={etiqueta}>Cada (días)</span>
            <InputNumero enteros value={cadaDias} onChange={setCadaDias} ariaLabel="Cada cuántos días" className={`${controlClass} min-h-11 text-right tabular-nums`} />
          </label>
          <div className="col-span-2 min-w-0 sm:col-span-1">
            <span className={etiqueta}>La primera, el</span>
            <DatePicker ariaLabel="Fecha de la primera cuota" value={primera} min={fecha || undefined} onChange={setPrimeraElegida} className={`${controlClass} min-h-11`} />
          </div>
          <button type="button" disabled={!iguales} onClick={() => { if (iguales) onCambio(iguales) }}
            className="presionable col-span-2 min-h-11 rounded-xl border border-border px-3 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50 sm:col-span-1">
            Armar iguales
          </button>
          {!conMonto
            ? <p className="col-span-full text-xs text-muted">Cargá el monto del gasto para calcular las cuotas.</p>
            : (cantidad ?? 0) > MAX_VENCIMIENTOS && <p className="col-span-full text-xs text-warning">Hasta {MAX_VENCIMIENTOS} cuotas por gasto.</p>}
        </div>
        <ChipGroup opciones={[{ value: 'importe' as const, label: 'En $' }, { value: 'porcentaje' as const, label: 'En %', disabled: !conMonto }]}
          value={enPorcentaje && conMonto ? 'porcentaje' : 'importe'} onChange={m => setEnPorcentaje(m === 'porcentaje')} />
        <ul className="space-y-3 sm:space-y-2">
          {vencimientos.map((v, i) => {
            const falta = faltaParaCuota(vencimientos, i, monto)
            return (
              <li key={i} className="grid grid-cols-[1.25rem_minmax(0,1fr)_auto] items-start gap-x-2 gap-y-2 sm:grid-cols-[1.25rem_minmax(0,1fr)_10rem_auto_auto]">
                <span className="flex h-11 items-center text-xs text-muted tabular-nums">{i + 1}</span>
                <DatePicker ariaLabel={`Fecha del vencimiento ${i + 1}`} value={v.fecha} min={fecha || undefined}
                  onChange={f => cambiar(i, { fecha: f })} className={`${controlClass} min-h-11`} />
                <button type="button" onClick={() => quitar(i)}
                  className="presionable flex size-11 shrink-0 items-center justify-center rounded-xl hover:bg-surface2 sm:order-last" aria-label={`Quitar el vencimiento ${i + 1}`}>
                  <IconTrash size={16} className="text-muted" aria-hidden />
                </button>
                <div className="col-start-2 min-w-0 sm:col-start-auto">
                  {enPorcentaje && conMonto ? (
                    <>
                      <InputNumero cantidad seleccionarAlEntrar value={v.importe == null ? null : porcentajeDeImporte(monto, v.importe)} placeholder="%"
                        onChange={x => cambiar(i, { importe: x == null ? null : importeDePorcentaje(monto, x) })}
                        ariaLabel={`Porcentaje del vencimiento ${i + 1}`} className={`${controlClass} min-h-11 text-right tabular-nums`} />
                      <span className="mt-1 block text-right text-xs text-muted tabular-nums">{v.importe == null ? '—' : formatearMonedaExacta(v.importe)}</span>
                    </>
                  ) : (
                    <CampoImporte seleccionarAlEntrar value={v.importe} onChange={x => cambiar(i, { importe: x })} placeholder={conMonto ? '$ o %' : '$'}
                      // «25%» se toma como porcentaje del monto y queda convertido en importe.
                      onKeyDown={e => {
                        if (e.key !== '%' || !conMonto) return
                        e.preventDefault()
                        // Una cuota nunca pasa del 100 %: ese número es un importe, no un porcentaje.
                        if (v.importe == null || v.importe > 100) return
                        e.currentTarget.blur()
                        cambiar(i, { importe: importeDePorcentaje(monto, v.importe) })
                      }}
                      ariaLabel={`Importe del vencimiento ${i + 1}`} className={`${controlClass} min-h-11 text-right tabular-nums`} />
                  )}
                </div>
                <button type="button" disabled={falta == null || falta === v.importe} onClick={() => cambiar(i, { importe: falta })}
                  aria-label={`Completar el vencimiento ${i + 1} con lo que falta`}
                  className="presionable min-h-11 rounded-xl px-2 text-sm font-medium text-text underline underline-offset-4 hover:bg-surface2 disabled:no-underline disabled:opacity-40">
                  Completar
                </button>
              </li>
            )
          })}
        </ul>
        <div className="flex flex-wrap items-center gap-2 text-xs">
          <button type="button" className={botonTexto} disabled={vencimientos.length >= MAX_VENCIMIENTOS}
            onClick={() => onCambio([...vencimientos, { fecha: '', importe: null }])}>
            <IconPlus size={15} aria-hidden /> Agregar vencimiento
          </button>
          {monto != null && diferencia != null && (
            <span aria-live="polite" className={estadoSuma(diferencia === 0)}>
              Suma {formatearMonedaExacta(suma)} de {formatearMonedaExacta(monto)}
              {diferencia === 0 ? '.' : diferencia > 0 ? `: faltan ${formatearMonedaExacta(diferencia)}.` : `: se pasa por ${formatearMonedaExacta(-diferencia)}.`}
            </span>
          )}
        </div>
      </div>
    </Field>
  )
}
