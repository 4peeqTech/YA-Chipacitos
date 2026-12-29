'use client'

import { useRouter } from 'next/navigation'
import { Fragment, useEffect, useRef, useState, useTransition } from 'react'
import Link from 'next/link'
import { IconAlertTriangle, IconCash, IconCheck, IconChevronDown, IconChevronLeft, IconChevronRight } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import DateRangePicker from '@/components/ui/DateRangePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { Field, controlClass } from '@/components/ui/Field'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { useToast } from '@/components/ui/ProveedorUI'
import { AvisoSinConfirmar, useSinConfirmar } from '@/components/ui/SinConfirmar'
import { puede } from '@/lib/permisos/acceso'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { aPagarElegido, comprasEntre, controlPosberry, previsualizar, sumarDias, textoSemana, transferenciaSugerida, type ControlPosberry } from '@/lib/tesoreria/liquidacion'
import { comprobanteTexto } from '@/lib/gastos/cuentaCorriente'
import AvisoMesCerrado from '../../gastos/AvisoMesCerrado'
import { anularLiquidacion, comprasPendientesLiquidacion, registrarLiquidacion, type CompraPendienteVista } from '../acciones'
import OpcionesCuenta, { AvisoSinSaldoInicial } from '../cuentas/OpcionesCuenta'
import { cuentaOperable, type CuentaResumen } from '../cuentas/tipos'

/** Un renglón de liquidacion_semana. */
export interface FilaSemana {
  local: string
  debia: number
  semana: number
  a_favor: number
  a_pagar: number
  liquidado: number
  cuenta_efectivo: string | null
  cuenta_transferencia: string | null
  /** T12: de `semana`, lo que se compara con Posberry (sin la churrería ni lo comprado a otro local). */
  comparable: number
}

/** Una factura de Posberry de la semana de un local (liquidacion_posberry). */
export interface FacturaPosberry {
  id: string
  cliente: string
  tipo: string
  punto_venta: number | null
  numero: number | null
  fecha: string
  total: number
  es_nc: boolean
}

/** Un renglón de liquidaciones_listar. */
export interface FilaLiquidacion {
  id: string
  local: string
  desde: string
  hasta: string
  fecha: string
  efectivo: number
  transferencia: number
  aplicado: number
  apertura: boolean
  nota: string | null
  registrado_por_nombre: string | null
  anulado_en: string | null
  anulado_motivo: string | null
  ultima: boolean
}

const $ = formatearMonedaExacta
/** «lunes 14 de dic.»: el día de la semana ayuda a reconocer la compra. */
const diaYFecha = (f: string) =>
  new Date(`${f}T12:00:00Z`).toLocaleDateString('es-AR', { weekday: 'long', day: 'numeric', month: 'short', timeZone: 'UTC' })
    .replace(',', '').replace(/^./, l => l.toUpperCase())
const botonPrim = 'presionable inline-flex min-h-11 items-center justify-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-bold text-black hover:opacity-90 disabled:opacity-40'
const botonSec = 'presionable inline-flex min-h-11 items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-40'

export default function LiquidacionClient({ desde, estaSemana, hoy, filas, historial, cuentas, posberry, sinCompras, errorCarga }: {
  desde: string
  estaSemana: string
  hoy: string
  filas: FilaSemana[]
  historial: FilaLiquidacion[]
  cuentas: CuentaResumen[]
  /** T10: por local vinculado, sus facturas de Posberry de la semana. null si no se pudieron traer. */
  posberry: Record<string, FacturaPosberry[]> | null
  /** T12: locales con facturas de Posberry esa semana que no están en `filas`. */
  sinCompras: { local: string; total: number }[]
  errorCarga: string | null
}) {
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || (puede(acceso, 'tesoreria.gestionar') && puede(acceso, 'gastos.pagar')))
  const [liquidando, setLiquidando] = useState<FilaSemana | null>(null)
  const [anulando, setAnulando] = useState<FilaLiquidacion | null>(null)
  const anterior = sumarDias(desde, -7)
  const siguiente = desde < estaSemana ? sumarDias(desde, 7) : null
  const aPagar = filas.reduce((s, f) => s + f.a_pagar, 0)
  const liquidado = filas.reduce((s, f) => s + f.liquidado, 0)
  const control = (f: FilaSemana) => posberry?.[f.local] ? controlPosberry(f.comparable, posberry[f.local]) : null
  const flecha = 'presionable flex size-11 shrink-0 items-center justify-center rounded-xl text-muted hover:bg-surface2 hover:text-text'

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconCash}
        titulo="Liquidación semanal"
        descripcion="Lo que cada local le compró a la fábrica en la semana y lo que rindió: sus compras quedan pagas y las cajas, al día."
        acciones={<AyudaLink seccion="admin" ancla="tesoreria-liquidacion" />}
      />

      <nav aria-label="Semana" className="flex max-w-3xl items-center gap-1.5 rounded-2xl border border-border bg-surface p-1.5">
        <Link href={`?desde=${anterior}`} aria-label={`Semana anterior: ${textoSemana(anterior)}`} className={flecha}>
          <IconChevronLeft size={20} aria-hidden />
        </Link>
        <p className="flex-1 text-center font-syne text-base font-bold text-text sm:text-lg">
          Semana {textoSemana(desde)}
          {desde === estaSemana && <span className="block font-sans text-xs font-medium text-muted sm:ml-2 sm:inline">esta semana</span>}
        </p>
        {siguiente ? (
          <Link href={`?desde=${siguiente}`} aria-label={`Semana siguiente: ${textoSemana(siguiente)}`} className={flecha}>
            <IconChevronRight size={20} aria-hidden />
          </Link>
        ) : <span className="size-11" aria-hidden />}
      </nav>

      <p className="max-w-3xl text-sm text-muted">
        Toma lo que cada local cargó en Fudo como compra a la fábrica o a la churrería (Gastos › Compras internas).
        Al liquidar, el efectivo rendido y la transferencia pasan de las cuentas del local a las que elijas, y sus compras quedan pagas,
        de la más vieja a la más nueva. Si rinde de más, queda a favor del local para la semana siguiente.
      </p>

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      {!errorCarga && filas.length === 0 && (
        <p className="rounded-2xl border border-border px-4 py-6 text-center text-sm text-muted">
          Ningún local tiene compras a la fábrica para liquidar {textoSemana(desde)}.
        </p>
      )}

      {filas.length > 0 && (
        <section aria-label="Locales" className="space-y-3">
          <p className="text-sm text-muted">
            Entre todos: <b className="tabular-nums text-text">{$(aPagar)}</b> por pagar
            {liquidado > 0 && <> · <b className="tabular-nums text-text">{$(liquidado)}</b> ya liquidado esta semana</>}
          </p>

          {/* Celular: tarjetas. */}
          <ul className="space-y-3 sm:hidden">
            {filas.map(f => (
              <li key={f.local} className="space-y-3 rounded-2xl border border-border bg-surface p-4">
                <div className="flex items-center justify-between gap-2">
                  <h2 className="font-syne text-base font-bold text-text">{f.local}</h2>
                  <span className={`text-sm font-semibold tabular-nums ${f.a_pagar > 0 ? 'text-warning' : 'text-success'}`}>
                    {f.a_pagar > 0 ? $(f.a_pagar) : 'Al día'}
                  </span>
                </div>
                <dl className="grid grid-cols-2 gap-x-3 gap-y-1 text-sm">
                  <dt className="text-muted">Debía de antes</dt><dd className="text-right tabular-nums text-text">{$(f.debia)}</dd>
                  <dt className="text-muted">Compró en la semana</dt><dd className="text-right tabular-nums text-text">{$(f.semana)}</dd>
                  {f.a_favor > 0 && <><dt className="text-muted">A favor</dt><dd className="text-right tabular-nums text-success">{$(f.a_favor)}</dd></>}
                  {f.liquidado > 0 && <><dt className="text-muted">Liquidado</dt><dd className="text-right tabular-nums text-text">{$(f.liquidado)}</dd></>}
                </dl>
                <Control c={control(f)} aparte={f.semana - f.comparable} facturas={posberry?.[f.local] ?? []} sinDatos={!posberry} />
                {gestiona && (
                  <button type="button" onClick={() => setLiquidando(f)} className={`${botonPrim} w-full`}>Liquidar</button>
                )}
              </li>
            ))}
          </ul>

          {/* Escritorio: tabla. */}
          {/* relative: sin él, el sr-only del encabezado se escapa del scroll y corre la página de costado. */}
          <div className="relative hidden overflow-x-auto rounded-2xl border border-border bg-surface sm:block">
            <table className="w-full text-sm">
              <thead>
                <tr className="border-b border-border text-left text-xs text-muted">
                  <th className="px-4 py-2.5 font-semibold">Local</th>
                  <th className="px-4 py-2.5 text-right font-semibold">Debía de antes</th>
                  <th className="px-4 py-2.5 text-right font-semibold">Compró en la semana</th>
                  <th className="px-4 py-2.5 text-right font-semibold">Según Posberry</th>
                  <th className="px-4 py-2.5 text-right font-semibold">A favor</th>
                  <th className="px-4 py-2.5 text-right font-semibold">Por pagar</th>
                  <th className="px-4 py-2.5 text-right font-semibold">Liquidado</th>
                  {gestiona && <th className="px-4 py-2.5"><span className="sr-only">Acción</span></th>}
                </tr>
              </thead>
              <tbody className="divide-y divide-border">
                {filas.map(f => { const c = control(f); return (
                  <Fragment key={f.local}>
                  <tr>
                    <td className="px-4 py-3 font-semibold text-text">{f.local}</td>
                    <td className="px-4 py-3 text-right tabular-nums text-text">{$(f.debia)}</td>
                    <td className="px-4 py-3 text-right tabular-nums text-text">{$(f.semana)}</td>
                    <td className="px-4 py-3 text-right tabular-nums">
                      {!c ? <span className="text-faint">—</span> : (
                        <span className={`inline-flex items-center justify-end gap-1 ${c.avisar ? 'font-semibold text-warning' : 'text-text'}`}>
                          {c.avisar ? <IconAlertTriangle size={14} aria-hidden /> : <IconCheck size={14} className="text-success" aria-hidden />}
                          {$(c.posberry)}
                        </span>
                      )}
                    </td>
                    <td className={`px-4 py-3 text-right tabular-nums ${f.a_favor > 0 ? 'text-success' : 'text-faint'}`}>{f.a_favor > 0 ? $(f.a_favor) : '—'}</td>
                    <td className={`px-4 py-3 text-right font-semibold tabular-nums ${f.a_pagar > 0 ? 'text-warning' : 'text-success'}`}>{f.a_pagar > 0 ? $(f.a_pagar) : 'Al día'}</td>
                    <td className={`px-4 py-3 text-right tabular-nums ${f.liquidado > 0 ? 'text-text' : 'text-faint'}`}>{f.liquidado > 0 ? $(f.liquidado) : '—'}</td>
                    {gestiona && (
                      <td className="px-4 py-2 text-right">
                        <button type="button" onClick={() => setLiquidando(f)} className={f.a_pagar > 0 ? botonPrim : botonSec}>Liquidar</button>
                      </td>
                    )}
                  </tr>
                  {(!c || c.avisar || f.semana - f.comparable > 0.005) && (
                    <tr>
                      <td colSpan={gestiona ? 8 : 7} className="px-4 pb-3 pt-0">
                        <Control c={c} aparte={f.semana - f.comparable} facturas={posberry?.[f.local] ?? []} sinDatos={!posberry} />
                      </td>
                    </tr>
                  )}
                  </Fragment>
                )})}
              </tbody>
            </table>
          </div>
        </section>
      )}

      {sinCompras.length > 0 && <SinCompras locales={sinCompras} />}

      <Historial historial={historial} gestiona={gestiona} onAnular={setAnulando} />

      <Modal open={!!liquidando} onClose={() => setLiquidando(null)} title={liquidando ? `Liquidar ${liquidando.local}` : 'Liquidar'} size="lg">
        {liquidando && <ModalLiquidar fila={liquidando} desde={desde} hoy={hoy} cuentas={cuentas} onClose={() => setLiquidando(null)} />}
      </Modal>
      <Modal open={!!anulando} onClose={() => setAnulando(null)} title="Anular la liquidación">
        {anulando && <ModalAnular liq={anulando} onClose={() => setAnulando(null)} />}
      </Modal>
    </div>
  )
}

const pct = (n: number) => `${n.toLocaleString('es-AR', { maximumFractionDigits: 1 })} %`

/** Fudo contra Posberry de la semana (T10). Es un aviso: no frena la liquidación. */
function Control({ c, aparte, facturas, sinDatos }: { c: ControlPosberry | null; aparte: number; facturas: FacturaPosberry[]; sinDatos: boolean }) {
  if (sinDatos) return <p className="text-xs text-muted">No pudimos traer las facturas de Posberry para compararlas.</p>
  if (!c) return (
    <p className="text-xs text-muted">
      Posberry: este local no tiene un cliente vinculado. Vinculalo en{' '}
      <Link href="/admin/tesoreria/clientes" className="font-semibold text-text underline decoration-accent decoration-2 underline-offset-4">Tesorería › Clientes</Link>{' '}
      (la ficha de su «Suc. …») para compararlo.
    </p>
  )
  const nota = aparte > 0.005 ? `Sin contar ${$(aparte)} de la churrería o de otros locales, que no están en Posberry.` : null
  if (!c.avisar) return (
    <p className="flex items-start gap-1.5 text-xs text-muted">
      <IconCheck size={14} className="mt-px shrink-0 text-success" aria-hidden />
      <span>Fudo: {$(c.fudo)} · Posberry: {$(c.posberry)}{nota && <span className="block">{nota}</span>}</span>
    </p>
  )
  return (
    <details className="group rounded-xl border border-warning/40 bg-warning-bg px-3 py-1">
      <summary className="flex min-h-11 cursor-pointer list-none items-center justify-between gap-3 text-sm text-warning">
        <span className="flex items-start gap-2">
          <IconAlertTriangle size={15} className="mt-0.5 shrink-0" aria-hidden />
          <span>
            Fudo: <b className="tabular-nums">{$(c.fudo)}</b> · Posberry: <b className="tabular-nums">{$(c.posberry)}</b>
            <span className="block text-xs sm:ml-2 sm:inline">
              Posberry facturó {$(Math.abs(c.diferencia))} {c.diferencia > 0 ? 'más' : 'menos'}{c.porcentaje !== null && <span className="whitespace-nowrap"> ({pct(Math.abs(c.porcentaje))})</span>}
            </span>
          </span>
        </span>
        <IconChevronDown size={15} className="shrink-0 transition-transform group-open:rotate-180" aria-hidden />
      </summary>
      <div className="space-y-2 pb-2 text-xs">
        <p className="text-warning">Revisá las compras del local y las facturas de la fábrica antes de liquidar. Podés liquidar igual.</p>
        {nota && <p className="text-muted">{nota}</p>}
        {facturas.length === 0 ? (
          <p className="text-muted">La fábrica no le facturó nada en Posberry esta semana.</p>
        ) : (
          <ul className="divide-y divide-border rounded-lg border border-border bg-surface">
            {facturas.map(fa => (
              <li key={fa.id} className="flex items-baseline justify-between gap-3 px-3 py-2">
                <span className="min-w-0 text-text">{formatearFecha(fa.fecha)} · {comprobanteTexto(fa)}</span>
                <span className={`whitespace-nowrap tabular-nums ${fa.es_nc ? 'text-success' : 'text-text'}`}>{fa.es_nc ? `− ${$(fa.total)}` : $(fa.total)}</span>
              </li>
            ))}
          </ul>
        )}
      </div>
    </details>
  )
}

/** T12 (Nico): la fábrica les facturó, pero no cargaron nada en Fudo y por eso no están para liquidar. */
function SinCompras({ locales }: { locales: { local: string; total: number }[] }) {
  return (
    <section aria-labelledby="sin-compras" className="max-w-3xl space-y-3 rounded-2xl border border-warning/40 bg-warning-bg p-4">
      <h2 id="sin-compras" className="flex items-start gap-2 text-sm font-bold text-warning">
        <IconAlertTriangle size={16} className="mt-0.5 shrink-0" aria-hidden /> Sin compras cargadas
      </h2>
      <p className="text-sm text-text">
        La fábrica les facturó en Posberry esta semana, pero el local no cargó la compra. No se pueden liquidar hasta que la cargue.
      </p>
      <ul className="divide-y divide-border rounded-xl border border-border bg-surface text-sm">
        {locales.map(l => (
          <li key={l.local} className="flex items-baseline justify-between gap-3 px-3 py-2.5">
            <span className="min-w-0 font-semibold text-text">{l.local}</span>
            <span className="whitespace-nowrap tabular-nums text-text">{$(l.total)}</span>
          </li>
        ))}
      </ul>
    </section>
  )
}

function Historial({ historial, gestiona, onAnular }: { historial: FilaLiquidacion[]; gestiona: boolean; onAnular: (l: FilaLiquidacion) => void }) {
  const semanales = historial.filter(l => !l.apertura)
  if (semanales.length === 0) return null
  return (
    <section aria-labelledby="liq-historial" className="space-y-3">
      <h2 id="liq-historial" className="font-syne text-lg font-bold text-text">Liquidaciones de esta semana</h2>
      <ul className="divide-y divide-border rounded-2xl border border-border bg-surface">
        {semanales.map(l => (
          <li key={l.id} className="flex flex-col gap-2 px-4 py-3 sm:flex-row sm:items-center sm:justify-between">
            <div className="min-w-0 space-y-0.5 text-sm">
              {/* Anulada: importe tachado y la insignia (con opacidad, el texto gris no llegaba al contraste mínimo). */}
              <p className="font-semibold text-text">
                {l.local} · <span className={`tabular-nums ${l.anulado_en ? 'line-through' : ''}`}>{formatearMonedaExacta(l.efectivo + l.transferencia)}</span>
                {l.anulado_en && <span className="ml-2 rounded-full bg-surface2 px-2 py-0.5 text-2xs font-bold uppercase text-muted">Anulada</span>}
              </p>
              <p className="text-muted">
                {[l.efectivo > 0 ? `efectivo ${formatearMonedaExacta(l.efectivo)}` : null, l.transferencia > 0 ? `transferencia ${formatearMonedaExacta(l.transferencia)}` : null].filter(Boolean).join(' · ')}
                {' · '}el {formatearFecha(l.fecha)}{l.registrado_por_nombre ? `, ${l.registrado_por_nombre}` : ''}
              </p>
              {l.nota && <p className="text-text">{l.nota}</p>}
              {l.anulado_en && l.anulado_motivo && <p className="text-muted">Se anuló: «{l.anulado_motivo}»</p>}
            </div>
            {gestiona && l.ultima && (
              <button type="button" onClick={() => onAnular(l)} className={`${botonSec} shrink-0`}>Anular</button>
            )}
          </li>
        ))}
      </ul>
      <p className="text-xs text-muted">Se anula de la más nueva a la más vieja de cada local: la siguiente pudo haber usado lo que quedó a favor.</p>
    </section>
  )
}

function ModalLiquidar({ fila, desde, hoy, cuentas, onClose }: { fila: FilaSemana; desde: string; hoy: string; cuentas: CuentaResumen[]; onClose: () => void }) {
  const toast = useToast()
  const router = useRouter()
  const [pendiente, startTransition] = useTransition()
  const operables = cuentas.filter(cuentaOperable)
  const delLocal = operables.filter(c => c.unidad === fila.local)
  const otras = operables.filter(c => c.unidad !== fila.local)
  const cajasLocal = delLocal.filter(c => c.tipo === 'efectivo')
  const bancosLocal = delLocal.filter(c => c.tipo !== 'efectivo')
  const cajasDestino = otras.filter(c => c.tipo === 'efectivo')
  const bancosDestino = otras.filter(c => c.tipo !== 'efectivo')
  // En los desplegables se suman, apagadas, las que todavía no tienen saldo inicial.
  const enLista = (delLocal: boolean, efectivo: boolean) => cuentas.filter(c => (c.unidad === fila.local) === delLocal && (c.tipo === 'efectivo') === efectivo)
  // Por defecto: el efectivo a la caja de Administración (se lo rinden a Ceci) y la transferencia al banco de la fábrica.
  const porUnidad = (lista: CuentaResumen[], unidad: string) => lista.find(c => (c.unidad ?? '').toUpperCase().includes(unidad))?.id ?? ''

  const [efectivo, setEfectivo] = useState<number | null>(null)
  const [efOrigen, setEfOrigen] = useState(cajasLocal.find(c => c.id === fila.cuenta_efectivo)?.id ?? cajasLocal[0]?.id ?? '')
  const [efDestino, setEfDestino] = useState(porUnidad(cajasDestino, 'ADMINISTRACION') || cajasDestino[0]?.id || '')
  // 22-12: la transferencia la escribe Ceci o la toma de «Usar $X»; nunca se llena sola
  // (en el QA del 21-12 se registró una transferencia que nadie había escrito).
  const [transf, setTransf] = useState<number | null>(null)
  // Después de «Usar», la transferencia sigue a la sugerida (si cambian las compras o el efectivo, se
  // recalcula) hasta que Ceci escribe otro monto (QA 22-12: quedaba vieja y sobraba a favor).
  const [usaSugerida, setUsaSugerida] = useState(false)
  // 22-12: qué compras paga (vienen todas tildadas; se pagan de la más vieja a la más nueva).
  const [compras, setCompras] = useState<CompraPendienteVista[] | null>(null)
  const [errorCompras, setErrorCompras] = useState<string | null>(null)
  const [elegidas, setElegidas] = useState<Set<string>>(new Set())
  // 23-12 (Ceci): elegir las compras de unas fechas en vez de destildar una por una.
  const [rango, setRango] = useState({ desde: '', hasta: '' })
  const lista = useRef<HTMLUListElement>(null)
  const [trOrigen, setTrOrigen] = useState(bancosLocal.find(c => c.id === fila.cuenta_transferencia)?.id ?? bancosLocal[0]?.id ?? '')
  const [trDestino, setTrDestino] = useState(porUnidad(bancosDestino, 'FABRICA') || bancosDestino[0]?.id || '')
  const [fecha, setFecha] = useState(hoy)
  const [nota, setNota] = useState('')
  const [intento, setIntento] = useState(false)

  useEffect(() => {
    let vigente = true
    comprasPendientesLiquidacion(fila.local, desde).then(r => {
      if (!vigente) return
      if (!r.ok) { setErrorCompras(r.error); return }
      setCompras(r.data)
      setElegidas(new Set(r.data.map(c => c.gastoId)))
    })
    return () => { vigente = false }
  }, [fila.local, desde])

  const ef = efectivo ?? 0
  // Sin la lista (no cargó), se liquida como antes: todas, de la más vieja a la más nueva.
  const aPagar = compras ? aPagarElegido(compras, elegidas, fila.a_favor) : fila.a_pagar
  // Sin Mercado Pago ni banco del local no hay de dónde transferir: no se sugiere (QA 21-12).
  const sugerida = transferenciaSugerida(aPagar, ef, bancosLocal.length > 0)
  const tr = usaSugerida ? sugerida : (transf ?? 0)
  const vista = previsualizar({ aPagar, efectivo: ef, transferencia: tr })
  const todas = !!compras && compras.length > 0 && elegidas.size === compras.length

  // La lista tiene su propio scroll: al elegir por fechas se lleva a la primera tildada.
  useEffect(() => {
    const ul = lista.current
    const primera = rango.desde ? ul?.querySelector('input:checked')?.closest('li') : null
    if (ul && primera) ul.scrollTop = primera.offsetTop
  }, [rango])

  function elegirPorFechas(d: string, h: string) {
    if (!compras) return
    setRango({ desde: d, hasta: h })
    setElegidas(d && h ? comprasEntre(compras, d, h) : new Set(compras.map(c => c.gastoId)))
  }

  function alternar(id: string) {
    setRango({ desde: '', hasta: '' })
    setElegidas(prev => {
      const n = new Set(prev)
      if (n.has(id)) n.delete(id); else n.add(id)
      return n
    })
  }
  const error = !compras && !errorCompras ? 'Esperá a que carguen las compras del local.'
    : vista.total <= 0 ? 'Cargá el efectivo rendido, la transferencia o los dos.'
    : ef > 0 && (!efOrigen || !efDestino) ? 'Elegí de qué caja sale el efectivo y a cuál entra.'
    : tr > 0 && (!trOrigen || !trDestino) ? 'Elegí de qué cuenta sale la transferencia y a cuál entra.'
    : null

  const corte = useSinConfirmar('la liquidación quedó registrada', onClose, pendiente)

  function guardar() {
    setIntento(true)
    if (error) return
    startTransition(async () => {
      const r = await corte.llamar(registrarLiquidacion({
        local: fila.local, desde, fecha,
        efectivo: ef, efectivoOrigen: ef > 0 ? efOrigen : null, efectivoDestino: ef > 0 ? efDestino : null,
        transferencia: tr, transferenciaOrigen: tr > 0 ? trOrigen : null, transferenciaDestino: tr > 0 ? trDestino : null,
        nota: nota.trim() || null,
        // Siempre la lista que vio Ceci (no se paga una compra que llegó con el modal abierto). Si la lista
        // vino cortada por el tope de filas de la base (1000) y están todas tildadas, va null: la base paga todas.
        gastos: compras && !(todas && compras.length >= 1000) ? [...elegidas] : null,
      }))
      if (!r) return
      if (!r.ok) { toast.error(r.error); return }
      toast.success(r.data.aFavor > 0.004 ? `${fila.local} liquidado · ${$(r.data.aFavor)} a favor`
        : r.data.queda > 0.004 ? `${fila.local}: quedan ${$(r.data.queda)} por pagar` : `${fila.local} liquidado`)
      onClose()
      // Por si el refresh() del servidor tarda: se vio dos veces la lista vieja después de guardar (QA 20-12).
      router.refresh()
    })
  }

  return (
    <div className="space-y-4">
      <p className="rounded-xl border border-border bg-surface2 px-4 py-3 text-sm text-muted">
        Semana {textoSemana(desde)}: por pagar <b className="tabular-nums text-text">{$(aPagar)}</b>
        {compras && !todas && <> de las compras elegidas</>}
        {fila.a_favor > 0 && <> (ya descontado lo que tenía a favor, {$(fila.a_favor)})</>}.
      </p>

      <fieldset className="min-w-0 space-y-2 rounded-xl border border-border p-3">
        <legend className="px-1 text-sm font-semibold text-text">Qué compras paga</legend>
        {errorCompras ? (
          <p className="text-sm text-warning">{errorCompras} Se van a pagar todas, de la más vieja a la más nueva.</p>
        ) : !compras ? (
          <p className="text-sm text-muted">Trayendo las compras del local…</p>
        ) : compras.length === 0 ? (
          <p className="text-sm text-muted">{fila.local} no tiene compras por pagar: lo que rinda queda a favor.</p>
        ) : (
          <>
            <div className="flex flex-wrap items-center justify-between gap-2 text-sm text-muted">
              <span>Se pagan de la más vieja a la más nueva. Destildá las que no paga o elegilas por fecha.</span>
            </div>
            <div className="flex flex-wrap items-center gap-2">
              <DateRangePicker desde={rango.desde} hasta={rango.hasta} onChange={elegirPorFechas} max={hoy} atajos={false}
                placeholder="Elegir por fechas" ariaLabel="Elegir las compras por fechas" />
              <button type="button" onClick={() => elegirPorFechas(desde, sumarDias(desde, 6))}
                className="presionable min-h-11 rounded-lg px-2 text-sm font-semibold text-text underline decoration-accent decoration-2 underline-offset-4">
                Solo la semana {textoSemana(desde)}
              </button>
            </div>
            <div className="flex flex-wrap items-center justify-between gap-2 text-sm text-muted">
              <span role="status">
                {rango.desde && elegidas.size === 0
                  ? <span className="font-medium text-warning">No hay compras por pagar en esas fechas.</span>
                  : <><b className="tabular-nums text-text">{elegidas.size}</b> de {compras.length} {compras.length === 1 ? 'elegida' : 'elegidas'}</>}
              </span>
              <button type="button" onClick={() => { setRango({ desde: '', hasta: '' }); setElegidas(todas ? new Set() : new Set(compras.map(c => c.gastoId))) }}
                className="presionable min-h-11 rounded-lg px-2 font-semibold text-text underline decoration-accent decoration-2 underline-offset-4">
                {todas ? 'Ninguna' : 'Todas'}
              </button>
            </div>
            <ul ref={lista} className="relative max-h-72 divide-y divide-border overflow-y-auto rounded-lg border border-border">
              {compras.map(c => (
                <li key={c.gastoId}>
                  <label className="flex min-h-11 cursor-pointer items-center gap-3 px-3 py-2 text-sm hover:bg-surface2">
                    <input type="checkbox" checked={elegidas.has(c.gastoId)} onChange={() => alternar(c.gastoId)}
                      className="size-5 shrink-0 accent-[var(--color-accent)]" />
                    <span className="min-w-0 flex-1">
                      {/* QA 21-12: casi todas dicen lo mismo; la fecha (con el día) es lo que las distingue. */}
                      <span className="block font-medium text-text">{diaYFecha(c.fecha)}</span>
                      <span className="block truncate text-xs text-muted">
                        {[c.detalle ?? 'Compra a la fábrica', c.comprobante, c.saldo < c.monto - 0.004 ? `de ${$(c.monto)}` : null].filter(Boolean).join(' · ')}
                      </span>
                    </span>
                    <span className="shrink-0 font-semibold tabular-nums text-text">{$(c.saldo)}</span>
                  </label>
                </li>
              ))}
            </ul>
          </>
        )}
      </fieldset>

      {delLocal.length === 0 && (
        <p className="rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning">
          {fila.local} no tiene cuentas con saldo inicial. Cargá su caja y su Mercado Pago en{' '}
          <Link href="/admin/cajas" className="font-semibold underline decoration-2 underline-offset-4">Parámetros › Cuentas</Link>.
        </p>
      )}

      <fieldset className="space-y-3 rounded-xl border border-border p-3">
        <legend className="px-1 text-sm font-semibold text-text">Efectivo rendido</legend>
        <Field label="Importe">
          <CampoImporte value={efectivo} onChange={setEfectivo} ariaLabel="Efectivo rendido" placeholder="0,00" />
        </Field>
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="Sale de">
            <select className={`${controlClass} min-h-11`} value={efOrigen} onChange={e => setEfOrigen(e.target.value)} aria-label="Caja de la que sale el efectivo">
              <OpcionesCuenta cuentas={enLista(true, true)} vacia={`Una caja de ${fila.local}`} />
            </select>
          </Field>
          <Field label="Entra en">
            <select className={`${controlClass} min-h-11`} value={efDestino} onChange={e => setEfDestino(e.target.value)} aria-label="Caja en la que entra el efectivo">
              <OpcionesCuenta cuentas={enLista(false, true)} vacia="Elegí una caja" />
            </select>
          </Field>
        </div>
      </fieldset>

      <fieldset className="space-y-3 rounded-xl border border-border p-3">
        <legend className="px-1 text-sm font-semibold text-text">Transferencia</legend>
        <Field label="Importe" ayuda={usaSugerida
          ? 'Es lo que falta pagar menos el efectivo: si cambiás las compras o el efectivo, se recalcula.'
          : sugerida > 0 && Math.abs(tr - sugerida) > 0.004 ? 'Si el local transfirió lo que falta pagar, tocá «Usar».' : undefined}>
          <CampoImporte value={usaSugerida ? sugerida : transf} onChange={v => { setTransf(v); setUsaSugerida(false) }} ariaLabel="Transferencia" placeholder="0,00" />
        </Field>
        {sugerida > 0 && !usaSugerida && Math.abs(tr - sugerida) > 0.004 && (
          <button type="button" onClick={() => setUsaSugerida(true)}
            className="presionable min-h-11 rounded-lg px-2 text-sm font-semibold text-text underline decoration-accent decoration-2 underline-offset-4">
            Usar {$(sugerida)}
          </button>
        )}
        <div className="grid gap-3 sm:grid-cols-2">
          <Field label="Sale de">
            <select className={`${controlClass} min-h-11`} value={trOrigen} onChange={e => setTrOrigen(e.target.value)} aria-label="Cuenta de la que sale la transferencia">
              <OpcionesCuenta cuentas={enLista(true, false)} vacia={`Mercado Pago o banco de ${fila.local}`} />
            </select>
          </Field>
          <Field label="Entra en">
            <select className={`${controlClass} min-h-11`} value={trDestino} onChange={e => setTrDestino(e.target.value)} aria-label="Cuenta en la que entra la transferencia">
              <OpcionesCuenta cuentas={enLista(false, false)} vacia="Elegí una cuenta" />
            </select>
          </Field>
        </div>
      </fieldset>

      {/* Sin ninguna cuenta del local lista, el aviso de arriba ya dice dónde cargarlo. */}
      {delLocal.length > 0 && <AvisoSinSaldoInicial cuentas={cuentas} />}

      <div className="grid gap-3 sm:grid-cols-2">
        <Field label="Fecha">
          <DatePicker value={fecha} onChange={setFecha} max={hoy} ariaLabel="Fecha de la liquidación" />
        </Field>
        <Field label="Nota" ayuda="Opcional. Por ejemplo: el número de la factura de Posberry.">
          <input className={`${controlClass} min-h-11`} value={nota} onChange={e => setNota(e.target.value)} maxLength={300} aria-label="Nota" />
        </Field>
        <AvisoMesCerrado fecha={fecha} className="sm:col-span-2" />
      </div>

      {vista.total > 0 && (
        <p role="status" className="rounded-xl border border-border bg-surface2 px-4 py-3 text-sm text-muted">
          Rinde <b className="tabular-nums text-text">{$(vista.total)}</b>
          {vista.queda > 0 && <>: cubre {$(vista.cubre)} y quedan <b className="tabular-nums text-warning">{$(vista.queda)}</b> por pagar para la semana siguiente.</>}
          {vista.queda === 0 && vista.aFavor === 0 && <>: cubre todo lo que debía.</>}
          {vista.aFavor > 0 && <>: cubre todo y quedan <b className="tabular-nums text-success">{$(vista.aFavor)}</b> a favor del local.</>}
        </p>
      )}
      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}

      <AvisoSinConfirmar estado={corte} />
      <div className="flex gap-2">
        <button type="button" onClick={corte.aviso ? corte.revisarYCerrar : onClose} disabled={corte.revisando} className={`${botonSec} flex-1`}>{corte.aviso ? 'Cerrar y revisar' : 'Cancelar'}</button>
        <button type="button" onClick={guardar} disabled={pendiente || corte.revisando} className={`${botonPrim} flex-1`}>
          {pendiente ? 'Guardando…' : 'Liquidar'}
        </button>
      </div>
    </div>
  )
}

function ModalAnular({ liq, onClose }: { liq: FilaLiquidacion; onClose: () => void }) {
  const toast = useToast()
  const router = useRouter()
  const [pendiente, startTransition] = useTransition()
  const [motivo, setMotivo] = useState('')
  const [intento, setIntento] = useState(false)

  function anular() {
    setIntento(true)
    if (!motivo.trim()) return
    startTransition(async () => {
      const r = await anularLiquidacion(liq.id, motivo)
      if (!r.ok) { toast.error(r.error); return }
      toast.success('Liquidación anulada')
      onClose()
      // Por si el refresh() del servidor tarda: se vio dos veces la lista vieja después de guardar (QA 20-12).
      router.refresh()
    })
  }

  return (
    <div className="space-y-4">
      <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">
        Se anulan las transferencias de {liq.local} ({formatearMonedaExacta(liq.efectivo + liq.transferencia)}) y sus compras vuelven a quedar por pagar.
        Queda en el historial con el motivo.
      </p>
      <Field label="Motivo" obligatorio>
        <input className={`${controlClass} min-h-11 ${intento && !motivo.trim() ? 'border-brand-red' : ''}`} value={motivo}
          onChange={e => setMotivo(e.target.value)} maxLength={300} aria-label="Motivo" autoFocus />
      </Field>
      {intento && !motivo.trim() && <p role="alert" className="text-sm font-medium text-brand-red">Contá por qué se anula.</p>}
      <div className="flex gap-2">
        <button type="button" onClick={onClose} className={`${botonSec} flex-1`}>Volver</button>
        <button type="button" onClick={anular} disabled={pendiente} className={`${botonPrim} flex-1`}>
          {pendiente ? 'Anulando…' : 'Anular'}
        </button>
      </div>
    </div>
  )
}
