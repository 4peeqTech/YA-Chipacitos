'use client'

import AvisoMesCerrado from '../../gastos/AvisoMesCerrado'
import { useEffect, useState, useTransition } from 'react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { Puntos } from '@/components/ui/Cargando'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { formatearMonedaExacta } from '@/lib/formato'
import { TIPOS_CUENTA, type TipoCuenta } from '@/lib/gastos/formas'
import { ajustarSaldo, saldoAFecha } from '../acciones'
import { cuentaOperable, type CuentaResumen } from './tipos'

interface Props {
  open: boolean
  onClose: () => void
  cuentas: CuentaResumen[]
  hoy: string
  /** Si se abre desde el detalle de una cuenta, esa. */
  cuentaSugerida: string | null
}

// El cuerpo se monta al abrir (Modal no dibuja nada cerrado): arranca limpio cada vez.
export default function ModalAjuste(props: Props) {
  return (
    <Modal open={props.open} onClose={props.onClose} title="Ajustar saldo" size="lg">
      <Cuerpo {...props} />
    </Modal>
  )
}

function Cuerpo({ onClose, cuentas, hoy, cuentaSugerida }: Props) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const operables = cuentas.filter(cuentaOperable)
  const [cuenta, setCuenta] = useState(operables.some(x => x.id === cuentaSugerida) ? cuentaSugerida! : '')
  const [fecha, setFecha] = useState(hoy)
  const [real, setReal] = useState<number | null>(null)
  const [motivo, setMotivo] = useState('')
  const [sistema, setSistema] = useState<{ clave: string; saldo: number | null } | null>(null)
  const [intento, setIntento] = useState(false)

  const c = operables.find(x => x.id === cuenta) ?? null

  // Saldo del sistema a esa fecha: lo calcula la base (mismo número que va a guardar).
  const clave = c && fecha ? `${c.id}|${fecha}` : null
  useEffect(() => {
    if (!clave) return
    const [id, f] = clave.split('|')
    let vigente = true
    void saldoAFecha(id, f).then(r => {
      if (!vigente) return
      if (r.ok) setSistema({ clave, saldo: r.data })
      else toast.error(r.error)
    })
    return () => { vigente = false }
  }, [clave]) // eslint-disable-line react-hooks/exhaustive-deps

  const saldoSistema = sistema && sistema.clave === clave ? sistema.saldo : undefined
  const anteriorAlInicial = !!c?.saldo_inicial_fecha && fecha < c.saldo_inicial_fecha
  const diferencia = saldoSistema != null && real != null ? Math.round((real - saldoSistema) * 100) / 100 : null

  const error = !c ? 'Elegí la cuenta.'
    : anteriorAlInicial ? 'La fecha es anterior al saldo inicial de esa cuenta.'
    : real == null ? 'Poné el saldo real.'
    : !motivo.trim() ? 'Escribí el motivo del ajuste.'
    : null

  const cerrar = onClose

  function guardar() {
    setIntento(true)
    if (error || !c || real == null) return
    startTransition(async () => {
      const r = await ajustarSaldo({ cuenta: c.id, fecha, saldoReal: real, motivo })
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`${c.nombre}: saldo ajustado a ${formatearMonedaExacta(real)}`)
      cerrar()
    })
  }

  return (
      <div className="space-y-4">
        <p className="text-sm text-muted">
          Contá la caja o mirá el home banking y poné lo que hay. La diferencia con el sistema queda registrada con el motivo y el saldo pasa a ser el real.
        </p>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="Cuenta" obligatorio>
            <select className={controlClass} value={cuenta} onChange={e => { setCuenta(e.target.value); setReal(null) }} aria-label="Cuenta">
              <option value="">Elegí una cuenta</option>
              {operables.map(x => (
                <option key={x.id} value={x.id}>
                  {x.nombre} · {TIPOS_CUENTA[x.tipo as TipoCuenta] ?? x.tipo}{x.unidad ? ` · ${x.unidad}` : ''}
                </option>
              ))}
            </select>
          </Field>
          <Field label="Fecha del conteo" obligatorio>
            <DatePicker value={fecha} onChange={setFecha} max={hoy} min={c?.saldo_inicial_fecha ?? undefined} ariaLabel="Fecha del conteo" />
          </Field>
          <AvisoMesCerrado fecha={fecha} className="sm:col-span-2" />
          <div>
            <p className="mb-1.5 text-xs font-semibold uppercase tracking-wider text-accent-fg">Según el sistema</p>
            <p className="flex min-h-10 items-center text-lg font-semibold tabular-nums text-text">
              {!c ? <span className="text-sm font-normal text-muted">Elegí la cuenta</span>
                : anteriorAlInicial ? <span className="text-sm font-normal text-muted">Antes del saldo inicial</span>
                : saldoSistema === undefined ? <Puntos />
                : saldoSistema == null ? '—' : formatearMonedaExacta(saldoSistema)}
            </p>
          </div>
          <Field label="Saldo real" obligatorio ayuda="Lo que contaste en la caja o dice el home banking.">
            <CampoImporte value={real} onChange={setReal} ariaLabel="Saldo real" placeholder="0,00" />
          </Field>
        </div>

        {diferencia != null && (
          <p className={`rounded-xl border px-4 py-3 text-sm font-medium ${diferencia === 0 ? 'border-success bg-green-bg text-success' : 'border-warning bg-warning-bg text-warning'}`}>
            {diferencia === 0
              ? 'Coincide con el sistema. Igual queda registrado como control.'
              : <>Diferencia de <span className="tabular-nums">{diferencia > 0 ? '+' : '−'}{formatearMonedaExacta(Math.abs(diferencia))}</span>: queda registrada con el motivo y el saldo pasa a ser el real.</>}
          </p>
        )}

        <Field label="Motivo" obligatorio ayuda="Por ejemplo: «conteo de cierre de caja» o «comisión del banco que no estaba cargada».">
          <input className={controlClass} value={motivo} onChange={e => setMotivo(e.target.value)} maxLength={300} aria-label="Motivo" />
        </Field>

        {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}

        <div className="flex gap-2">
          <button type="button" onClick={cerrar} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2">
            Cancelar
          </button>
          <button type="button" onClick={guardar} disabled={pendiente} className="presionable min-h-11 flex-1 rounded-xl bg-accent text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
            {pendiente ? 'Guardando…' : 'Guardar ajuste'}
          </button>
        </div>
      </div>
  )
}
