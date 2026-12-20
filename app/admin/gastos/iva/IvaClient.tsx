'use client'

import { useTransition } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { IconAlertTriangle, IconReceiptTax } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import SelectorMes from '@/components/ui/SelectorMes'
import { formatearMoneda } from '@/lib/formato'
import { nombrePeriodo } from '@/lib/gastos/periodos'
import { contarComprobantes, type ComprobanteIva, type PosicionRazon } from '@/lib/gastos/iva'

const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`
const dm = (f: string) => `${f.slice(8, 10)}/${f.slice(5, 7)}`

const TIPOS: Record<string, string> = {
  A: 'Fact. A', NC: 'NC', FCA: 'Fact. A', FCB: 'Fact. B', FCC: 'Fact. C', FCM: 'Fact. M',
  NCA: 'NC A', NCB: 'NC B', NCC: 'NC C', NCM: 'NC M', NDA: 'ND A', NDB: 'ND B', NDM: 'ND M',
}

export default function IvaClient({
  mes, mesHoy, razones, errorCarga,
}: {
  mes: string
  mesHoy: string
  razones: PosicionRazon[]
  errorCarga: string | null
}) {
  const router = useRouter()
  const [cargando, startTransition] = useTransition()

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconReceiptTax}
        titulo="Posición de IVA"
        descripcion="El IVA de las compras contra el de las ventas del mayorista y de los locales, por razón social."
        acciones={<AyudaLink seccion="admin" ancla="gastos-iva" />}
      />

      <SelectorMes mes={mes} max={mesHoy} ocupado={cargando}
        onElegir={m => startTransition(() => router.push(`?mes=${m}`, { scroll: false }))}
        leyenda="Tocá un mes para ir directo." />

      <p className="max-w-3xl text-sm text-muted">
        Es una guía para la gestión, no la liquidación del contador. Las ventas de los locales con Fudo entran con el IVA de cada
        factura que emitieron, agrupadas por día; Goya e Ituzaingó (Posberry) todavía no. Las compras cuentan por el mes al que se imputan.
      </p>

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      {!errorCarga && razones.length === 0 && (
        <p className="rounded-2xl border border-border px-4 py-6 text-center text-sm text-muted">
          No hay facturas A de compras ni ventas del mayorista en {nombrePeriodo(mes)}.
        </p>
      )}

      <div className={`space-y-6 transition-opacity ${cargando ? 'opacity-60' : ''}`} aria-busy={cargando}>
        {razones.map(r => <Razon key={r.id ?? 'sin'} r={r} />)}
      </div>
    </div>
  )
}

function Razon({ r }: { r: PosicionRazon }) {
  const aPagar = r.diferencia > 0
  const noRi = r.condicionIva != null && r.condicionIva !== 'RI'
  return (
    <section aria-label={r.nombre} className="space-y-4 rounded-2xl border border-border bg-surface p-4">
      <div className="space-y-1">
        <h2 className="font-syne text-lg font-bold text-text">{r.nombre}</h2>
        {r.id == null && (
          <p className="text-sm text-muted">
            Unidades que todavía no tienen razón social. Asignala en{' '}
            <Link href="/admin/unidades" className="font-semibold text-text underline decoration-2 underline-offset-4">Parámetros › Unidades y razones sociales</Link>{' '}
            para separar el IVA de cada una.
          </p>
        )}
        {noRi && (
          <p className="text-sm text-warning">
            Figura como {r.condicionIva === 'monotributo' ? 'monotributo' : 'exenta'}: no liquida IVA, los números son solo de referencia.
          </p>
        )}
      </div>

      <dl className="grid gap-3 sm:grid-cols-3">
        <div className="rounded-xl bg-surface2 px-3 py-2.5">
          <dt className="text-xs text-muted">IVA de las ventas (débito)</dt>
          <dd className="text-lg font-semibold tabular-nums text-text">{formatearMoneda(r.debito.iva)}</dd>
        </div>
        <div className="rounded-xl bg-surface2 px-3 py-2.5">
          <dt className="text-xs text-muted">IVA de las compras (crédito)</dt>
          <dd className="text-lg font-semibold tabular-nums text-text">{formatearMoneda(r.credito.total)}</dd>
          {r.credito.percepciones !== 0 && (
            <dd className="text-xs text-muted tabular-nums">
              {formatearMoneda(r.credito.iva)} de IVA + {formatearMoneda(r.credito.percepciones)} de percepciones
            </dd>
          )}
        </div>
        <div className={`rounded-xl px-3 py-2.5 ${aPagar ? 'bg-warning-bg' : 'bg-green-bg'}`}>
          <dt className={`text-xs font-semibold ${aPagar ? 'text-warning' : 'text-success'}`}>{aPagar ? 'A pagar' : 'A favor'}</dt>
          <dd className={`font-syne text-xl font-bold tabular-nums ${aPagar ? 'text-warning' : 'text-success'}`}>{formatearMoneda(Math.abs(r.diferencia))}</dd>
        </div>
      </dl>

      {r.sinDesglose.length > 0 && (
        <details className="group rounded-xl border border-warning bg-warning-bg">
          <summary className="presionable flex min-h-11 cursor-pointer list-none items-start gap-2 px-3 py-2.5 text-sm font-semibold text-warning">
            <IconAlertTriangle size={17} className="mt-0.5 shrink-0" aria-hidden />
            <span>
              {plural(r.sinDesglose.length, 'factura A o NC cargada sin el IVA separado no suma', 'facturas A o NC cargadas sin el IVA separado no suman')} al crédito.
              Abrila y completá el desglose.
            </span>
          </summary>
          <Lista comprobantes={r.sinDesglose} lado="credito" mostrarTotal />
        </details>
      )}

      <div className="space-y-2">
        <Detalle titulo="Ventas" comprobantes={r.debito.comprobantes} lado="debito" total={r.debito.iva} />
        <Detalle titulo="Compras" comprobantes={r.credito.comprobantes} lado="credito" total={r.credito.total} />
      </div>

      {r.facturasC.cantidad > 0 && (
        <p className="text-xs text-muted">
          Además hubo {plural(r.facturasC.cantidad, 'factura C', 'facturas C')} de los locales por {formatearMoneda(r.facturasC.total)}: no llevan IVA y no se cuentan.
        </p>
      )}
      {r.sinFactura.cantidad > 0 && (
        <p className="text-xs text-muted">
          Además hubo {plural(r.sinFactura.cantidad, 'venta', 'ventas')} sin factura en Posberry por {formatearMoneda(r.sinFactura.total)}: no llevan IVA y no se cuentan.
        </p>
      )}
    </section>
  )
}

function Detalle({ titulo, comprobantes, lado, total }: { titulo: string; comprobantes: ComprobanteIva[]; lado: 'credito' | 'debito'; total: number }) {
  if (comprobantes.length === 0) {
    return <p className="rounded-xl bg-surface2 px-3 py-2.5 text-sm text-muted">{titulo}: ningún comprobante con IVA este mes.</p>
  }
  return (
    <details className="group rounded-xl bg-surface2">
      <summary className="presionable flex min-h-11 cursor-pointer list-none items-center justify-between gap-3 px-3 text-sm">
        <span className="text-text">{titulo} <span className="text-muted">({contarComprobantes(comprobantes).toLocaleString('es-AR')})</span></span>
        <span className="shrink-0 font-semibold tabular-nums text-text">{formatearMoneda(total)}</span>
      </summary>
      <Lista comprobantes={comprobantes} lado={lado} />
    </details>
  )
}

function Lista({ comprobantes, lado, mostrarTotal = false }: { comprobantes: ComprobanteIva[]; lado: 'credito' | 'debito'; mostrarTotal?: boolean }) {
  return (
    <ul className="divide-y divide-border px-3 pb-2 text-sm">
      {comprobantes.map(c => {
        const texto = (
          <>
            <span className="min-w-0">
              <span className="text-text">{c.contraparte}</span>
              <span className="block text-xs text-muted">
                {[dm(c.fecha), [TIPOS[c.tipo] ?? c.tipo, c.numero].filter(Boolean).join(' '), lado === 'credito' ? c.unidad : null].filter(Boolean).join(' · ')}
              </span>
            </span>
            <span className="shrink-0 text-right tabular-nums text-text">
              {formatearMoneda(mostrarTotal ? c.total : c.iva + c.percepcion)}
              {!mostrarTotal && c.percepcion !== 0 && <span className="block text-xs text-muted">incl. {formatearMoneda(c.percepcion)} percep.</span>}
            </span>
          </>
        )
        return (
          <li key={c.id}>
            {lado === 'credito' ? (
              <Link href={`/admin/gastos?gasto=${c.id}`} className="presionable flex min-h-11 items-baseline justify-between gap-3 py-2 hover:underline">
                {texto}
              </Link>
            ) : (
              <div className="flex items-baseline justify-between gap-3 py-2">{texto}</div>
            )}
          </li>
        )
      })}
    </ul>
  )
}
