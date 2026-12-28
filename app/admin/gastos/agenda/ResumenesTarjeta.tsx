'use client'

import { useEffect, useState, useTransition } from 'react'
import { IconCircleCheck, IconCreditCard } from '@tabler/icons-react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { Puntos } from '@/components/ui/Cargando'
import { Field, controlClass } from '@/components/ui/Field'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { useToast } from '@/components/ui/ProveedorUI'
import { puede } from '@/lib/permisos/acceso'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { TIPOS_CUENTA, type TipoCuenta } from '@/lib/gastos/formas'
import { nombreMesCorto } from '@/lib/gastos/tarjeta'
import { cuotasPendientesTarjeta, deudaAnteriorTarjeta } from '../acciones'
import { pagarResumenTarjeta } from '../../tesoreria/acciones'

/** tarjeta_resumenes: lo que se debe de cada tarjeta en un mes. */
export interface ResumenTarjeta {
  cuentaId: string
  tarjeta: string
  /** Null: la deuda que la tarjeta tenía al cargarla (sin cuotas). */
  mes: string | null
  cuotas: number
  importe: number
}

/** Cuenta desde la que se puede pagar un resumen (con saldo inicial, activa, no tarjeta). */
export interface CuentaOrigen {
  id: string
  nombre: string
  tipo: string
  unidad: string | null
  saldoInicialFecha: string
}

type Cuota = Awaited<ReturnType<typeof cuotasPendientesTarjeta>> extends infer R ? R extends { ok: true; data: infer D } ? D extends (infer X)[] ? X : never : never : never

/**
 * G8: las cuotas de tarjeta sin pagar, agrupadas en «Resumen <tarjeta> <mes>».
 * «Pagar resumen» arma el movimiento de una cuenta a la tarjeta con esas cuotas.
 */
export default function ResumenesTarjeta({ resumenes, origenes, hoy }: { resumenes: ResumenTarjeta[]; origenes: CuentaOrigen[]; hoy: string }) {
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const [pagando, setPagando] = useState<ResumenTarjeta | null>(null)
  if (resumenes.length === 0) return null
  const mesHoy = `${hoy.slice(0, 7)}-01`
  const total = resumenes.reduce((s, r) => s + r.importe, 0)

  return (
    <section aria-label="Resúmenes de tarjeta" className="space-y-2">
      <h2 className="flex flex-wrap items-baseline justify-between gap-2 text-sm font-semibold text-muted">
        <span className="inline-flex items-center gap-1.5"><IconCreditCard size={16} aria-hidden /> Resúmenes de tarjeta</span>
        <span className="tabular-nums text-text">{formatearMonedaExacta(total)}</span>
      </h2>
      <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
        {resumenes.map(r => (
          <li key={`${r.cuentaId}-${r.mes ?? 'deuda'}`} className="flex flex-wrap items-center justify-between gap-x-3 gap-y-2 px-4 py-3">
            <div className="min-w-0 flex-1 basis-48">
              <p className="font-medium text-text">{r.mes ? `Resumen ${r.tarjeta} ${nombreMesCorto(r.mes)}` : `Deuda anterior ${r.tarjeta}`}</p>
              <p className="text-xs text-muted">
                {r.mes ? (r.cuotas === 1 ? '1 cuota' : `${r.cuotas} cuotas`) : 'lo que la tarjeta debía al cargarla en el sistema'}
                {r.mes && r.mes < mesHoy && <span className="text-warning"> · de un mes que ya pasó</span>}
              </p>
            </div>
            <p className="shrink-0 font-semibold tabular-nums text-text">{formatearMonedaExacta(r.importe)}</p>
            {gestiona && (
              <button type="button" onClick={() => setPagando(r)}
                className="presionable min-h-11 w-full rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 sm:w-auto">
                Pagar resumen
              </button>
            )}
          </li>
        ))}
      </ul>
      {gestiona && <PagarResumen resumen={pagando} origenes={origenes} hoy={hoy} onClose={() => setPagando(null)} />}
    </section>
  )
}

function PagarResumen({ resumen, origenes, hoy, onClose }: { resumen: ResumenTarjeta | null; origenes: CuentaOrigen[]; hoy: string; onClose: () => void }) {
  return (
    <Modal open={!!resumen} onClose={onClose} title={resumen ? `Pagar resumen ${resumen.tarjeta}` : ''} size="lg" pantallaCompletaMobile>
      {resumen && <Cuerpo resumen={resumen} origenes={origenes} hoy={hoy} onClose={onClose} />}
    </Modal>
  )
}

function Cuerpo({ resumen, origenes, hoy, onClose }: { resumen: ResumenTarjeta; origenes: CuentaOrigen[]; hoy: string; onClose: () => void }) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const [cuotas, setCuotas] = useState<Cuota[] | null>(null)
  const [queda, setQueda] = useState<number | null>(null)
  const [deuda, setDeuda] = useState<number | null>(null)
  const [elegidas, setElegidas] = useState<Set<string>>(new Set())
  const [origen, setOrigen] = useState(origenes.length === 1 ? origenes[0].id : '')
  const [fecha, setFecha] = useState(hoy)
  const [intento, setIntento] = useState(false)

  // Las cuotas pendientes de la tarjeta (vienen tildadas las del mes elegido) y lo que queda de la deuda anterior
  // (viene entera si se abrió desde «Deuda anterior»).
  useEffect(() => {
    let vigente = true
    void cuotasPendientesTarjeta(resumen.cuentaId).then(r => {
      if (!vigente) return
      if (!r.ok) { toast.error(r.error); setCuotas([]); return }
      setCuotas(r.data)
      setElegidas(new Set(r.data.filter(c => c.mes === resumen.mes).map(c => c.id)))
    })
    void deudaAnteriorTarjeta(resumen.cuentaId).then(r => {
      if (!vigente) return
      const q = r.ok ? r.data : 0
      setQueda(q)
      if (resumen.mes == null && q > 0) setDeuda(q)
    })
    return () => { vigente = false }
  }, [resumen.cuentaId, resumen.mes, toast])

  const cuenta = origenes.find(o => o.id === origen) ?? null
  const deCuotas = Math.round((cuotas ?? []).filter(c => elegidas.has(c.id)).reduce((s, c) => s + c.importe, 0) * 100) / 100
  const total = Math.round((deCuotas + (deuda ?? 0)) * 100) / 100
  const meses = [...new Set((cuotas ?? []).map(c => c.mes))]
  const error =
    !cuenta ? 'Elegí de qué cuenta sale la plata.'
    : !fecha ? 'Elegí la fecha del pago.'
    : fecha < cuenta.saldoInicialFecha ? `La fecha es anterior al saldo inicial de ${cuenta.nombre}.`
    : deuda != null && queda != null && deuda > queda + 0.004 ? `De la deuda anterior quedan ${formatearMonedaExacta(queda)}.`
    : total <= 0 ? 'Elegí las cuotas que paga el resumen (o la deuda anterior).'
    : null

  function alternar(id: string) {
    setElegidas(s => { const n = new Set(s); if (n.has(id)) n.delete(id); else n.add(id); return n })
  }

  function guardar() {
    setIntento(true)
    if (error || !cuenta) return
    startTransition(async () => {
      const r = await pagarResumenTarjeta({ fecha, origen: cuenta.id, tarjeta: resumen.cuentaId, importe: total, cuotas: [...elegidas], deudaAnterior: deuda ?? 0 })
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`Resumen pagado · ${formatearMonedaExacta(total)} de ${cuenta.nombre} a ${resumen.tarjeta}`)
      onClose()
    })
  }

  return (
    <div className="space-y-5">
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Desde la cuenta" obligatorio>
          <select aria-label="Cuenta desde la que se paga" value={origen} onChange={e => setOrigen(e.target.value)}
            className={`${controlClass} min-h-11 ${intento && !cuenta ? 'border-brand-red' : ''}`}>
            <option value="">{origenes.length ? 'Elegí la cuenta…' : 'No hay cuentas con saldo inicial'}</option>
            {origenes.map(o => <option key={o.id} value={o.id}>{o.nombre} · {TIPOS_CUENTA[o.tipo as TipoCuenta] ?? o.tipo}{o.unidad ? ` · ${o.unidad}` : ''}</option>)}
          </select>
        </Field>
        <Field label="Fecha del pago" obligatorio>
          <DatePicker value={fecha} onChange={setFecha} max={hoy} min={cuenta?.saldoInicialFecha} ariaLabel="Fecha del pago del resumen" className={`${controlClass} min-h-11`} />
        </Field>
      </div>

      <section aria-label="Cuotas que paga" className="space-y-2">
        <p className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Cuotas que paga</p>
        {cuotas == null ? <p className="flex min-h-11 items-center"><Puntos /></p> : cuotas.length === 0 ? (
          <p className="text-sm text-muted">Esta tarjeta no tiene cuotas sin pagar.{queda ? ' Abajo podés pagar su deuda anterior.' : ''}</p>
        ) : meses.map(mes => (
          <div key={mes} className="space-y-1">
            <p className="text-sm font-semibold text-muted">{nombreMesCorto(mes)}</p>
            <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
              {cuotas.filter(c => c.mes === mes).map(c => (
                <li key={c.id}>
                  <label className="flex min-h-11 cursor-pointer items-center gap-3 px-3 py-2 hover:bg-surface2">
                    <input type="checkbox" className="size-5 shrink-0 accent-accent" checked={elegidas.has(c.id)} onChange={() => alternar(c.id)} />
                    <span className="min-w-0 flex-1">
                      <span className="block text-sm font-medium text-text">{c.proveedor} · <span className="whitespace-nowrap">cuota {c.nro} de {c.de}</span></span>
                      <span className="block text-xs text-muted">Compra del {formatearFecha(c.fechaCompra)}{c.detalle ? ` · ${c.detalle}` : ''}</span>
                    </span>
                    <span className="shrink-0 text-sm font-semibold tabular-nums text-text">{formatearMonedaExacta(c.importe)}</span>
                  </label>
                </li>
              ))}
            </ul>
          </div>
        ))}
        {queda != null && queda > 0 && (
          <div className="grid gap-4 sm:grid-cols-2">
            <Field label="Deuda anterior que paga" ayuda={`Lo que la tarjeta debía al cargarla y no tiene cuotas: quedan ${formatearMonedaExacta(queda)}.`}>
              <CampoImporte value={deuda} onChange={setDeuda} ariaLabel="Deuda anterior que paga" placeholder="0,00"
                className={`${controlClass} min-h-11 text-right font-semibold tabular-nums ${intento && deuda != null && deuda > queda + 0.004 ? 'border-brand-red' : ''}`} />
            </Field>
          </div>
        )}
        <p className="flex flex-wrap items-baseline justify-between gap-2 rounded-xl bg-surface2 px-4 py-3 text-sm">
          <span className="text-muted">{deuda ? 'El pago es las cuotas elegidas más la deuda anterior' : 'El pago es la suma de las cuotas elegidas'}</span>
          <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(total)}</span>
        </p>
        <p className="text-xs text-muted">
          Sale de la cuenta y la tarjeta deja de deber esas cuotas desde la fecha del pago. Si te equivocás, se anula desde Tesorería › Cuentas.
        </p>
      </section>

      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}

      <div className="sticky -bottom-4 -mx-4 -mb-4 grid grid-cols-2 gap-2 border-t border-border bg-surface px-4 pt-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:static sm:mx-0 sm:mb-0 sm:flex sm:justify-end sm:bg-transparent sm:px-0 sm:pb-0">
        <button type="button" onClick={onClose} disabled={pendiente}
          className="presionable min-h-11 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2">Cancelar</button>
        <button type="button" onClick={guardar} disabled={pendiente}
          className="presionable min-h-11 inline-flex items-center justify-center gap-2 rounded-xl bg-accent px-5 text-sm font-semibold text-black hover:opacity-90 disabled:opacity-50">
          {pendiente ? <Puntos /> : <IconCircleCheck size={16} aria-hidden />} Pagar {formatearMonedaExacta(total)}
        </button>
      </div>
    </div>
  )
}
