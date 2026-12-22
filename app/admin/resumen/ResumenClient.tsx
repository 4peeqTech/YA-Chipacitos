'use client'

import { useEffect, useRef, useState, type ReactNode } from 'react'
import {
  IconAlertTriangle, IconArrowsLeftRight, IconBuildingStore, IconBuildingWarehouse, IconChartBar, IconChevronDown, IconCoin,
  IconRefresh, IconScale, IconShoppingBag,
} from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import KpiCard from '@/components/ui/KpiCard'
import EmptyState from '@/components/ui/EmptyState'
import EstadoBadge from '@/components/ui/EstadoBadge'
import SelectorMes, { type EstadoMes } from '@/components/ui/SelectorMes'
import { Skeleton } from '@/components/ui/Skeleton'
import { Puntos } from '@/components/ui/Cargando'
import { controlClass } from '@/components/ui/Field'
import { formatearMoneda } from '@/lib/formato'
import { mensajeError } from '@/lib/errores'
import { ESPERA_REINTENTO_MS, PEDIR_ESPERA, type ResumenVentasLocal } from '@/lib/fudoVentas'
import type { VentasMayorista } from '@/lib/ventasMayorista'
import { estadoResultados, sumarGastos, type EstadoResultados, type GastosUnidad, type Linea, type Tablero } from '@/lib/gastos/estadoResultados'
import { ventasSinIva, type IvaVentas } from '@/lib/gastos/resumenMes'
import { nombrePeriodo } from '@/lib/gastos/periodos'
import type { ControlMes } from '@/lib/tesoreria/liquidacion'

interface LocalData {
  local: string
  tieneFudo: boolean
  tablero: Tablero
  /** T9: por agrupación del Tablero, variables y fijos; lo sin clasificar aparte. */
  gastos: GastosUnidad
  /** Locales con Posberry (Goya, Ituzaingó): lo guardado por día y medio en el período. */
  ventasPosberry: { total: number; porMedio: Record<string, number> } | null
  /** YA! FABRICA (21-12): las facturas de venta del mayorista en Posberry, a clientes y a los locales. */
  ventasMayorista: VentasMayorista | null
  /** T12: el IVA de los comprobantes de Fudo; null si no hay ninguno importado del mes. */
  iva: IvaVentas | null
  /** El usuario no puede ver las ventas de Posberry o el IVA de las de Fudo: no son 0. */
  ventasSinPermiso: boolean
  /** T12: sus compras a la fábrica salen de las facturas de Posberry a su cliente vinculado. Solo los locales. */
  compras: { vinculado: boolean; facturas: number } | null
}

interface DatosMes {
  mes: string
  desde: string
  hasta: string
  parcial: boolean
  locales: LocalData[]
  /** Lo que vendió el mayorista contra lo que cargó cada local. null sin permiso. */
  control: ControlMes | null
}

/** Las ventas de un local, que se piden a Fudo de a una. */
type Ventas =
  | { estado: 'sin_fudo' }
  | { estado: 'espera' }
  | { estado: 'listo'; r: ResumenVentasLocal }
  | { estado: 'posberry'; total: number; porMedio: Record<string, number> }
  | { estado: 'mayorista'; m: VentasMayorista }
  | { estado: 'error'; error: string }
  | { estado: 'sin_permiso' }

const EN_PARALELO = 3
const num = (n: number) => n.toLocaleString('es-AR')
const pct = (n: number) => `${n.toLocaleString('es-AR', { maximumFractionDigits: 1 })} %`

/** Lo vendido, si ya se sabe. Un local sin Fudo ni Posberry vendió 0. */
function ventasDe(v: Ventas | undefined, iva: IvaVentas | null): number | null {
  if (!v) return null
  if (v.estado === 'listo') return ventasSinIva(v.r.total, iva)
  if (v.estado === 'posberry') return v.total
  if (v.estado === 'mayorista') return v.m.total
  if (v.estado === 'sin_fudo') return 0
  return null
}

/** Lo que hay que saber para leer bien el resultado de un local. */
function avisosDe(d: LocalData, v: Ventas | undefined): string[] {
  const vendido = ventasDe(v, d.iva)
  if (!vendido) return []
  const avisos: string[] = []
  if (v?.estado === 'posberry') avisos.push('Las ventas van con IVA: Posberry no nos pasa el de este local.')
  if (v?.estado === 'listo' && !d.iva) avisos.push('Las ventas van con IVA: no hay facturas de Fudo importadas de este mes.')
  if (d.compras && !d.compras.vinculado) avisos.push('Sus compras a la fábrica son las que cargó en Fudo: no tiene un cliente vinculado en Posberry.')
  else if (d.compras && d.compras.facturas === 0) avisos.push('La fábrica no le facturó nada en Posberry este mes: el resultado no tiene el costo de la mercadería.')
  return avisos
}

const tonoResultado = (n: number | null) => n === null ? 'text-text' : n < 0 ? 'text-danger' : 'text-success'

/** Un importe, o los puntos mientras llegan las ventas. */
function Monto({ n, esperando, className = '' }: { n: number | null; esperando?: boolean; className?: string }) {
  if (n === null) return esperando ? <Puntos /> : <span className={className}>—</span>
  return <span className={className}>{formatearMoneda(n)}</span>
}

function Renglon({ etiqueta, children, total, className = '' }: { etiqueta: ReactNode; children: ReactNode; total?: boolean; className?: string }) {
  return (
    <div className={`flex items-baseline justify-between gap-3 ${total ? 'border-t border-border pt-2 font-semibold text-text' : 'text-text'} ${className}`}>
      <span className="min-w-0">{etiqueta}</span>
      <span className="whitespace-nowrap tabular-nums">{children}</span>
    </div>
  )
}

function Detalle({ lineas }: { lineas: Linea[] }) {
  if (lineas.length === 0) return null
  return (
    <ul className="space-y-1 pl-3">
      {lineas.map(l => (
        <li key={l.nombre} className="flex items-baseline justify-between gap-3 text-xs text-muted">
          <span className="min-w-0">{l.nombre}</span>
          <span className="whitespace-nowrap tabular-nums">{formatearMoneda(l.total)}</span>
        </li>
      ))}
    </ul>
  )
}

/** Ventas − variables = contribución marginal, − fijos = resultado. Sin clasificar y fuera, aparte. */
function TablaEstado({ e, g, esperando, nota }: { e: EstadoResultados; g: GastosUnidad; esperando: boolean; nota?: ReactNode }) {
  return (
    <div className="space-y-2 text-sm">
      <Renglon etiqueta="Ventas"><Monto n={e.ventas} esperando={esperando} /></Renglon>
      <Renglon etiqueta="Costos variables">{e.variables ? `− ${formatearMoneda(e.variables)}` : formatearMoneda(0)}</Renglon>
      <Detalle lineas={g.variables} />
      <Renglon total etiqueta={<>Contribución marginal{e.margen !== null && <span className="block text-xs font-normal text-muted sm:ml-2 sm:inline">{pct(e.margen)} de lo vendido</span>}</>}>
        <Monto n={e.contribucion} esperando={esperando} />
      </Renglon>
      <Renglon etiqueta="Gastos fijos">{e.fijos ? `− ${formatearMoneda(e.fijos)}` : formatearMoneda(0)}</Renglon>
      <Detalle lineas={g.fijos} />
      <Renglon total etiqueta="Resultado" className="text-base">
        <Monto n={e.resultado} esperando={esperando} className={`font-bold ${tonoResultado(e.resultado)}`} />
      </Renglon>
      {nota}
      {e.sinClasificar !== 0 && (
        <details className="group rounded-xl border border-warning/40 bg-warning-bg px-3 py-2">
          <summary className="flex min-h-11 cursor-pointer list-none items-center justify-between gap-3 text-sm text-warning">
            <span className="flex items-center gap-2 font-semibold">
              <IconAlertTriangle size={15} className="shrink-0" /> Sin clasificar: {formatearMoneda(e.sinClasificar)}
            </span>
            <IconChevronDown size={15} className="shrink-0 transition-transform group-open:rotate-180" />
          </summary>
          <p className="pb-2 text-xs text-warning">
            No se restan del resultado: les falta la cuenta, o la cuenta no tiene lugar en el tablero. Clasificalos en Gastos y el resultado se completa.
          </p>
          <Detalle lineas={g.sinClasificar} />
        </details>
      )}
      {e.fuera !== 0 && (
        <p className="text-xs text-muted">
          Fuera del resultado (retiros, inversiones, cuotas de préstamos y lo que no va al tablero): <span className="tabular-nums">{formatearMoneda(e.fuera)}</span>
        </p>
      )}
    </div>
  )
}

function VentasDetalle({ v, iva }: { v: Ventas | undefined; iva: IvaVentas | null }) {
  const medios = v?.estado === 'listo' ? Object.entries(v.r.porMedio).sort((a, b) => b[1] - a[1])
    : v?.estado === 'posberry' ? Object.entries(v.porMedio).sort((a, b) => b[1] - a[1])
    : v?.estado === 'mayorista' ? [['A clientes', v.m.aClientes] as [string, number], ['A los locales', v.m.aLocales] as [string, number]].filter(([, n]) => n !== 0)
    : []
  const mayorMedio = Math.max(0, ...medios.map(([, monto]) => monto))
  const lista = (aria: string) => (
    <ul className="space-y-2.5" aria-label={aria}>
      {medios.map(([medio, monto]) => (
        <li key={medio} className="space-y-1">
          <div className="flex items-baseline justify-between gap-3 text-sm">
            <span className="min-w-0 truncate text-text">{medio}</span>
            <span className="whitespace-nowrap font-semibold tabular-nums text-text">{formatearMoneda(monto)}</span>
          </div>
          <div className="h-1.5 overflow-hidden rounded-full bg-surface2" aria-hidden>
            <div className="h-full rounded-full bg-accent" style={{ width: `${mayorMedio > 0 ? (monto / mayorMedio) * 100 : 0}%` }} />
          </div>
        </li>
      ))}
    </ul>
  )

  if (!v || v.estado === 'espera') return <p className="flex items-center gap-2 text-sm text-muted"><Puntos /> Trayendo de Fudo</p>
  if (v.estado === 'sin_fudo') return <p className="text-sm text-muted">No usa Fudo ni tiene ventas de Posberry en el mes.</p>
  if (v.estado === 'error') return <p className="text-sm text-warning">{v.error}</p>
  if (v.estado === 'sin_permiso') return <p className="text-sm text-muted">Tu usuario no tiene permiso para ver las ventas sin IVA ni las facturas de Posberry.</p>
  if (v.estado === 'mayorista') return (
    <>
      <p className="text-sm text-muted">
        <span className="font-semibold tabular-nums text-text">{num(v.m.facturas)}</span> {v.m.facturas === 1 ? 'factura' : 'facturas'} del mayorista.
        Lo facturado va sin IVA; lo que no tiene factura, completo.
        {v.m.aLocales !== 0 && ' Lo vendido a los locales, cada uno lo resta en Compras a fábrica.'}
      </p>
      {lista('Vendido a clientes y a los locales')}
      {v.m.propias !== 0 && (
        <p className="text-xs text-muted">
          Aparte: <span className="tabular-nums">{formatearMoneda(v.m.propias)}</span> facturados a «Suc. Fábrica», la propia fábrica. Falta definir qué son: por ahora no suman como venta ni como compra.
        </p>
      )}
    </>
  )
  if (v.estado === 'posberry') return medios.length > 0 ? lista('Vendido por medio de pago')
    : <p className="text-sm text-muted">Cobrado en el mes: <span className="font-semibold tabular-nums text-text">{formatearMoneda(v.total)}</span></p>
  if (v.r.ventas === 0) return <p className="text-sm text-muted">No hay ventas en Fudo para este local en el mes.</p>
  return (
    <>
      <p className="text-sm text-muted">
        <span className="font-semibold tabular-nums text-text">{num(v.r.ventas)}</span> ventas · ticket promedio{' '}
        <span className="font-semibold tabular-nums text-text">{formatearMoneda(v.r.ticket)}</span>
      </p>
      {iva && (
        <div className="space-y-1 rounded-xl bg-surface2 px-3 py-2 text-sm">
          <Renglon etiqueta="Cobrado">{formatearMoneda(v.r.total)}</Renglon>
          <Renglon etiqueta={<>IVA facturado <span className="text-xs text-muted">({num(iva.comprobantes)} comprobantes)</span></>}>− {formatearMoneda(iva.iva)}</Renglon>
          <Renglon total etiqueta="Ventas sin IVA">{formatearMoneda(ventasSinIva(v.r.total, iva))}</Renglon>
        </div>
      )}
      {lista('Cobrado por medio de pago')}
    </>
  )
}

function Cifra({ etiqueta, children, className = '' }: { etiqueta: string; children: ReactNode; className?: string }) {
  return (
    <span className={className}>
      <span className="block text-2xs uppercase tracking-wider text-muted">{etiqueta}</span>
      <span className="block text-sm font-semibold tabular-nums text-text">{children}</span>
    </span>
  )
}

function TarjetaLocal({ d, ventas: v, abiertaAlInicio }: { d: LocalData; ventas: Ventas | undefined; abiertaAlInicio: boolean }) {
  const [abierta, setAbierta] = useState(abiertaAlInicio)
  const e = estadoResultados(ventasDe(v, d.iva), d.gastos)
  const avisos = avisosDe(d, v)
  const esperando = !v || v.estado === 'espera'
  const Icono = d.tablero === 'fabrica' ? IconBuildingWarehouse : IconBuildingStore

  return (
    <section className="overflow-hidden rounded-2xl border border-border bg-surface">
      <button
        type="button"
        onClick={() => setAbierta(a => !a)}
        aria-expanded={abierta}
        className="flex w-full flex-wrap items-center justify-between gap-x-6 gap-y-2 px-4 py-3.5 text-left transition-colors hover:bg-surface2"
      >
        <span className="flex items-center gap-2 font-bold text-text">
          <Icono size={16} className="text-accent-fg" /> {d.local}
          {avisos.length > 0 && <IconAlertTriangle size={15} className="text-warning" role="img" aria-label="Tiene avisos" />}
        </span>
        <span className="flex w-full items-center gap-4 text-right sm:w-auto sm:gap-5">
          <Cifra etiqueta="Vendido" className="min-w-0 flex-1 text-left sm:flex-none sm:text-right"><Monto n={e.ventas} esperando={esperando} /></Cifra>
          <Cifra etiqueta="Margen" className="hidden sm:block">{e.margen !== null ? pct(e.margen) : esperando ? <Puntos /> : '—'}</Cifra>
          <Cifra etiqueta="Resultado" className="min-w-0 flex-1 sm:flex-none"><Monto n={e.resultado} esperando={esperando} className={tonoResultado(e.resultado)} /></Cifra>
          <IconChevronDown size={16} className={`shrink-0 text-muted transition-transform duration-200 ${abierta ? '' : '-rotate-90'}`} />
        </span>
      </button>

      {abierta && (
        <div className="grid divide-y divide-border border-t border-border md:grid-cols-2 md:divide-x md:divide-y-0">
          <div className="min-w-0 space-y-3 p-4">
            <h3 className="flex items-center gap-2 text-sm font-bold text-text">
              <IconScale size={15} className="text-accent" /> Estado de resultados
            </h3>
            <TablaEstado e={e} g={d.gastos} esperando={esperando} nota={avisos.map(a => (
              <p key={a} className="flex items-start gap-1.5 text-xs text-warning"><IconAlertTriangle size={14} className="mt-px shrink-0" aria-hidden /> {a}</p>
            ))} />
          </div>
          <div className="min-w-0 space-y-3 p-4">
            <h3 className="flex items-center gap-2 text-sm font-bold text-text">
              <IconShoppingBag size={15} className="text-accent" /> Ventas
              <span className="font-normal text-muted">({v?.estado === 'posberry' || v?.estado === 'mayorista' ? 'Posberry' : 'Fudo'})</span>
            </h3>
            <VentasDetalle v={v} iva={d.iva} />
          </div>
        </div>
      )}
    </section>
  )
}

/** Control cruzado del mes (Nico): venta del mayorista = compra de la sucursal. Es un aviso: no cambia el resultado. */
function ControlCruzado({ control, local }: { control: ControlMes; local: string }) {
  const filas = control.filas.filter(f => !local || f.local === local)
  if (filas.length === 0) return null
  const dif = (n: number) => n === 0 ? formatearMoneda(0) : `${n > 0 ? '+' : '−'} ${formatearMoneda(Math.abs(n))}`
  const nombre = (f: (typeof filas)[number]) => (
    <span className="flex items-center gap-1.5 font-semibold text-text">
      {f.local}{f.avisar && <IconAlertTriangle size={14} className="shrink-0 text-warning" role="img" aria-label="No coincide" />}
    </span>
  )
  const sinCargar = (f: (typeof filas)[number]) => f.fudo === 0 && f.posberry !== 0
  return (
    <section aria-labelledby="control-cruzado" className="space-y-3 rounded-2xl border border-border bg-surface p-4">
      <h2 id="control-cruzado" className="flex items-center gap-2 text-sm font-bold text-text">
        <IconArrowsLeftRight size={15} className="text-accent" /> Control de compras a la fábrica
      </h2>
      <p className="max-w-3xl text-sm text-muted">
        Lo que el mayorista le vendió a cada local (Posberry) contra lo que el local cargó como compra (Fudo), por el total de los comprobantes y sin churros. Tienen que dar igual.
      </p>
      <ul className="divide-y divide-border sm:hidden">
        {filas.map(f => (
          <li key={f.local} className="space-y-1 py-3 text-sm">
            {nombre(f)}
            <dl className="grid grid-cols-2 gap-x-3 gap-y-1">
              <dt className="text-muted">Vendió el mayorista</dt><dd className="text-right tabular-nums text-text">{formatearMoneda(f.posberry)}</dd>
              <dt className="text-muted">Cargó el local</dt><dd className="text-right tabular-nums text-text">{sinCargar(f) ? 'Nada cargado' : formatearMoneda(f.fudo)}</dd>
              <dt className="text-muted">Diferencia</dt><dd className={`text-right font-semibold tabular-nums ${f.avisar ? 'text-warning' : 'text-text'}`}>{dif(f.diferencia)}</dd>
            </dl>
          </li>
        ))}
        {!local && (
          <li className="space-y-1 py-3 text-sm font-semibold text-text">
            Total
            <dl className="grid grid-cols-2 gap-x-3 gap-y-1">
              <dt>Vendió el mayorista</dt><dd className="text-right tabular-nums">{formatearMoneda(control.total.posberry)}</dd>
              <dt>Cargaron los locales</dt><dd className="text-right tabular-nums">{formatearMoneda(control.total.fudo)}</dd>
              <dt>Diferencia</dt><dd className="text-right tabular-nums">{dif(control.total.diferencia)}</dd>
            </dl>
          </li>
        )}
      </ul>
      <table className="hidden w-full text-sm sm:table">
        <thead>
          <tr className="border-b border-border text-left text-xs text-muted">
            <th className="py-2 pr-4 font-semibold">Local</th>
            <th className="px-4 py-2 text-right font-semibold">Vendió el mayorista</th>
            <th className="px-4 py-2 text-right font-semibold">Cargó el local</th>
            <th className="py-2 pl-4 text-right font-semibold">Diferencia</th>
          </tr>
        </thead>
        <tbody className="divide-y divide-border">
          {filas.map(f => (
            <tr key={f.local}>
              <td className="py-2.5 pr-4">{nombre(f)}</td>
              <td className="px-4 py-2.5 text-right tabular-nums text-text">{formatearMoneda(f.posberry)}</td>
              <td className={`px-4 py-2.5 text-right tabular-nums ${sinCargar(f) ? 'text-muted' : 'text-text'}`}>{sinCargar(f) ? 'Nada cargado' : formatearMoneda(f.fudo)}</td>
              <td className={`py-2.5 pl-4 text-right tabular-nums ${f.avisar ? 'font-semibold text-warning' : 'text-text'}`}>{dif(f.diferencia)}</td>
            </tr>
          ))}
        </tbody>
        {!local && (
          <tfoot>
            <tr className="border-t border-border font-semibold text-text">
              <td className="py-2.5 pr-4">Total</td>
              <td className="px-4 py-2.5 text-right tabular-nums">{formatearMoneda(control.total.posberry)}</td>
              <td className="px-4 py-2.5 text-right tabular-nums">{formatearMoneda(control.total.fudo)}</td>
              <td className="py-2.5 pl-4 text-right tabular-nums">{dif(control.total.diferencia)}</td>
            </tr>
          </tfoot>
        )}
      </table>
    </section>
  )
}

export default function ResumenClient({ inicial, actual, primero, cerrados }: {
  /** El último mes cerrado, o el anterior al de hoy. */
  inicial: string
  actual: string
  /** El primer mes con gastos. */
  primero?: string
  cerrados: string[]
}) {
  const [mes, setMes] = useState(inicial)
  const [local, setLocal] = useState('')
  const [data, setData] = useState<DatosMes | null>(null)
  const [cargando, setCargando] = useState(true)
  const [error, setError] = useState<string | null>(null)
  const [intento, setIntento] = useState(0)
  const [ventas, setVentas] = useState<Record<string, Ventas>>({})
  const consulta = useRef(0)

  // Se consulta solo al cambiar el mes: no hay botón que apretar.
  useEffect(() => {
    const n = ++consulta.current
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setCargando(true)
    setError(null)
    fetch(`/api/resumen?mes=${mes}`)
      .then(async r => {
        const json = await r.json()
        if (!r.ok) throw new Error(json?.error ?? 'No se pudo cargar el resumen.')
        if (n === consulta.current) setData(json as DatosMes)
      })
      .catch((e: unknown) => { if (n === consulta.current) setError(mensajeError(e, 'No se pudo cargar el resumen.')) })
      .finally(() => { if (n === consulta.current) setCargando(false) })
  }, [mes, intento])

  // Las ventas, de Fudo: de a pocos locales a la vez, después de los gastos.
  useEffect(() => {
    if (!data) return
    const n = consulta.current
    const { desde, hasta, locales } = data
    const conFudo = locales.filter(d => d.tieneFudo && !d.ventasSinPermiso).map(d => d.local)
    // eslint-disable-next-line react-hooks/set-state-in-effect
    setVentas(Object.fromEntries(locales.map(d => [d.local, d.ventasSinPermiso ? { estado: 'sin_permiso' } : d.tieneFudo ? { estado: 'espera' }
      : d.ventasMayorista ? { estado: 'mayorista', m: d.ventasMayorista }
      : d.ventasPosberry ? { estado: 'posberry', total: d.ventasPosberry.total, porMedio: d.ventasPosberry.porMedio } : { estado: 'sin_fudo' }])))
    const cola = [...conFudo]
    const poner = (l: string, v: Ventas) => { if (n === consulta.current) setVentas(prev => ({ ...prev, [l]: v })) }
    const trabajador = async () => {
      for (let l = cola.shift(); l; l = cola.shift()) {
        if (n !== consulta.current) return
        for (let intento = 1; intento <= 2; intento++) {
          try {
            const qs = new URLSearchParams({ local: l, desde, hasta, tipo: 'ventas', solo: 'totales' })
            const r = await fetch(`/api/fudo/ventas?${qs}`)
            const j = await r.json().catch(() => ({ error: 'Fudo no respondió.' }))
            // Si Fudo pide esperar, se reintenta una vez.
            if (!r.ok && j.error === PEDIR_ESPERA && intento === 1) {
              await new Promise(res => setTimeout(res, ESPERA_REINTENTO_MS))
              continue
            }
            poner(l, r.ok ? { estado: 'listo', r: j.resumen } : { estado: 'error', error: j.error ?? 'Fudo no respondió.' })
          } catch {
            poner(l, { estado: 'error', error: 'Se cortó la conexión con Fudo.' })
          }
          break
        }
      }
    }
    void Promise.all(Array.from({ length: Math.min(EN_PARALELO, conFudo.length) }, trabajador))
  }, [data])

  const ventasDeLocal = (l: string): Ventas | undefined => ventas[l]
  const filtrada = (data?.locales ?? []).filter(d => !local || d.local === local)

  // Todo el grupo (o lo filtrado): sin las ventas de todos, no hay contribución ni resultado.
  const ventasFiltradas = filtrada.map(d => ventasDeLocal(d.local))
  const montos = filtrada.map((d, i) => ventasDe(ventasFiltradas[i], d.iva))
  const trayendoVentas = ventasFiltradas.some(v => !v || v.estado === 'espera')
  const conError = filtrada.filter((d, i) => ventasFiltradas[i]?.estado === 'error').map(d => d.local)
  const sinPermiso = filtrada.filter((d, i) => ventasFiltradas[i]?.estado === 'sin_permiso').map(d => d.local)
  const totalVentas = montos.every(m => m !== null) ? montos.reduce<number>((s, m) => s + (m ?? 0), 0) : null
  const gastosGrupo = sumarGastos(filtrada.map(d => d.gastos))
  const grupo = estadoResultados(totalVentas, gastosGrupo)
  const tickets = ventasFiltradas.reduce((s, v) => s + (v?.estado === 'listo' ? v.r.ventas : v?.estado === 'mayorista' ? v.m.facturas : 0), 0)
  // La compra interna: la fábrica la vende (suma en Ventas) y cada local la compra (Compras a fábrica).
  // Salen de las mismas facturas de Posberry, así que en el grupo se compensan.
  const aLocales = ventasFiltradas.reduce((s, v) => s + (v?.estado === 'mayorista' ? v.m.aLocales : 0), 0)
  const conAvisos = filtrada.filter((d, i) => avisosDe(d, ventasFiltradas[i]).length > 0).map(d => d.local)
  const estados: Record<string, EstadoMes> = { ...Object.fromEntries(cerrados.map(m => [m, { texto: 'cerrado' }])), [actual]: { texto: 'parcial' } }

  const notaGrupo = (
    <>
      {aLocales !== 0 && filtrada.length > 1 && sinPermiso.length === 0 && (
        <p className="text-xs text-muted">
          Los {formatearMoneda(aLocales)} que la fábrica les vendió a los locales suman en Ventas y se restan en Compras a fábrica: en el resultado del grupo se compensan.
        </p>
      )}
      {conAvisos.length > 0 && (
        <p className="flex items-start gap-1.5 text-xs text-warning">
          <IconAlertTriangle size={14} className="mt-px shrink-0" aria-hidden /> Hay avisos en {conAvisos.join(', ')}: abrí cada uno para ver qué le falta.
        </p>
      )}
      {sinPermiso.length > 0 && (
        <p className="text-xs text-muted">
          No tenés permiso para ver las ventas sin IVA ni las facturas de Posberry de {sinPermiso.join(', ')}: sin ellas no se puede calcular el resultado.
        </p>
      )}
      {conError.length > 0 && (
        <p className="text-xs text-warning">
          Faltan las ventas de {conError.join(', ')}: sin ellas no se puede calcular el total. Probá con Reintentar más arriba.
        </p>
      )}
    </>
  )

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconChartBar}
        titulo="Resumen por local"
        descripcion="Cuánto vendió y cuánto ganó cada local en el mes, sin IVA: ventas, costos variables, contribución marginal, gastos fijos y resultado."
      />
      <div className="flex max-w-3xl flex-col gap-3 sm:flex-row sm:items-center">
        <div className="min-w-0 flex-1">
          <SelectorMes mes={mes} min={primero} max={actual} actual={actual} ocupado={cargando} onElegir={setMes} estados={estados}
            etiqueta={mes === actual ? <span className="rounded-full bg-warning-bg px-2 py-0.5 text-xs font-semibold text-warning">parcial</span>
              : <EstadoBadge dominio="periodos" estado={cerrados.includes(mes) ? 'cerrado' : 'abierto'} />}
            leyenda="Tocá un mes para ir directo." />
        </div>
        <select
          aria-label="Filtrar por local"
          value={local}
          onChange={e => setLocal(e.target.value)}
          disabled={!data?.locales.length}
          className={`${controlClass} min-h-11 w-full sm:w-52`}
        >
          <option value="">Todos los locales</option>
          {(data?.locales ?? []).map(d => <option key={d.local} value={d.local}>{d.local}</option>)}
        </select>
      </div>
      <p className="max-w-3xl text-sm text-muted">
        {mes === actual && <><b className="font-semibold text-warning">Mes parcial:</b> {nombrePeriodo(mes)} todavía no terminó, y a las ventas de hoy les puede faltar descontar el IVA. </>}
        No tiene en cuenta el stock: si un local compró de más para el mes siguiente, este mes le da menos resultado.
      </p>
      {error ? (
        <div className="flex flex-wrap items-start justify-between gap-3 rounded-xl border border-warning bg-warning-bg px-4 py-3">
          <p className="flex items-start gap-2 text-sm font-medium text-warning">
            <IconAlertTriangle size={16} className="mt-0.5 shrink-0" /> {error}
          </p>
          <button type="button" onClick={() => setIntento(i => i + 1)} className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl border border-border bg-surface px-4 text-sm font-semibold text-text hover:bg-surface2">
            <IconRefresh size={15} /> Reintentar
          </button>
        </div>
      ) : cargando && !data ? (
        <div className="space-y-4" aria-live="polite">
          <div className="grid gap-3 sm:grid-cols-3">
            {[0, 1, 2].map(i => <Skeleton key={i} className="h-18.5 w-full rounded-2xl" />)}
          </div>
          {[0, 1].map(i => <Skeleton key={i} className="h-48 w-full rounded-2xl" />)}
        </div>
      ) : (
        <div className={`space-y-4 transition-opacity duration-200 ${cargando ? 'opacity-60' : ''}`} aria-busy={cargando}>
          <div className="grid gap-3 sm:grid-cols-3">
            <KpiCard icon={<IconShoppingBag size={18} />} label="Vendido" value={totalVentas === null ? '—' : formatearMoneda(totalVentas)}
              detalle={trayendoVentas ? 'trayendo de Fudo…' : `${num(tickets)} ventas y facturas`} />
            <KpiCard icon={<IconCoin size={18} />} label="Contribución marginal" value={grupo.contribucion === null ? '—' : formatearMoneda(grupo.contribucion)}
              detalle={grupo.margen !== null ? `${pct(grupo.margen)} de lo vendido` : undefined} />
            <KpiCard icon={<IconScale size={18} />} label="Resultado" value={grupo.resultado === null ? '—' : formatearMoneda(grupo.resultado)}
              tono={grupo.resultado === null ? 'neutro' : grupo.resultado < 0 ? 'peligro' : 'exito'}
              detalle={grupo.sinClasificar !== 0 ? `sin clasificar aparte: ${formatearMoneda(grupo.sinClasificar)}` : undefined} />
          </div>
          {filtrada.length === 0 ? (
            <div className="overflow-hidden rounded-2xl border border-border">
              <EmptyState
                icono={IconChartBar}
                titulo="No hay gastos ni ventas en el mes"
                descripcion="Probá con otro mes. Los gastos salen de Gastos y las ventas, de Fudo y Posberry."
              />
            </div>
          ) : (
            <>
              {filtrada.length > 1 && (
                <section className="space-y-3 rounded-2xl border border-border bg-surface p-4">
                  <h2 className="flex items-center gap-2 text-sm font-bold text-text">
                    <IconScale size={15} className="text-accent" /> Todo el grupo
                  </h2>
                  <TablaEstado e={grupo} g={gastosGrupo} esperando={trayendoVentas} nota={notaGrupo} />
                </section>
              )}
              {filtrada.map(d => (
                // Con un solo local a la vista se abre; con todos, cerradas (se ve lo principal en el encabezado).
                <TarjetaLocal key={`${d.local}-${filtrada.length === 1}`} d={d} ventas={ventasDeLocal(d.local)} abiertaAlInicio={filtrada.length === 1} />
              ))}
              {data?.control && <ControlCruzado control={data.control} local={local} />}
            </>
          )}
        </div>
      )}
    </div>
  )
}
