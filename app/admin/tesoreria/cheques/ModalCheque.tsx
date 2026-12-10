'use client'

import { useState, useTransition } from 'react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { esPropio, tipoTexto } from '@/lib/gastos/cheques'
import { marcarCheque } from '../acciones'
import AvisoMesCerrado from '../../gastos/AvisoMesCerrado'
import type { Cheque, CuentaBanco } from './ChequesClient'

export interface AccionCheque {
  tipo: 'debitar' | 'depositar' | 'rechazar' | 'anular'
  cheque: Cheque
}

interface Props {
  accion: AccionCheque | null
  bancos: CuentaBanco[]
  hoy: string
  onClose: () => void
}

function titulo(a: AccionCheque): string {
  const ch = `${tipoTexto(a.cheque.tipo) === 'E-Cheq' ? 'E-Cheq' : 'cheque'} N° ${a.cheque.numero}`
  switch (a.tipo) {
    case 'debitar': return `Se debitó el ${ch}`
    case 'depositar': return `Depositar el ${ch}`
    case 'rechazar': return `Rechazaron el ${ch}`
    case 'anular': return `Anular el ${ch}`
  }
}

// El cuerpo se monta al abrir (Modal no dibuja nada cerrado): arranca limpio cada vez.
export default function ModalCheque(props: Props) {
  return (
    <Modal open={!!props.accion} onClose={props.onClose} title={props.accion ? titulo(props.accion) : ''} accent={props.accion?.tipo === 'rechazar' ? 'red' : 'gold'}>
      {props.accion && <Cuerpo {...props} accion={props.accion} />}
    </Modal>
  )
}

function Cuerpo({ accion, bancos, hoy, onClose }: Props & { accion: AccionCheque }) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const { tipo, cheque: c } = accion
  const [fecha, setFecha] = useState(hoy)
  const [cuentaId, setCuentaId] = useState(bancos.length === 1 ? bancos[0].id : '')
  const [motivo, setMotivo] = useState('')
  const [intento, setIntento] = useState(false)
  const importe = formatearMonedaExacta(c.importe)
  // El débito o el rechazo no van antes del pago; el rechazo de un depositado, no antes del depósito.
  const minimo = tipo === 'rechazar' && c.estado === 'depositado' ? c.deposito_fecha : c.pago_fecha
  const cuenta = bancos.find(b => b.id === cuentaId)

  const error =
    tipo !== 'anular' && !fecha ? 'Elegí la fecha.'
    : tipo !== 'anular' && minimo && fecha < minimo ? `La fecha no puede ser anterior al ${formatearFecha(minimo)}.`
    : tipo === 'depositar' && !cuenta ? 'Elegí en qué banco se deposita.'
    : (tipo === 'rechazar' || tipo === 'anular') && !motivo.trim() ? (tipo === 'rechazar' ? 'Contá por qué lo rechazaron.' : 'Contá por qué se anula.')
    : null

  const explicacion =
    tipo === 'debitar' ? `Desde esa fecha, ${c.cuenta_nombre ?? 'la cuenta'} baja ${importe}. El gasto ya estaba pagado desde que se entregó el cheque.`
    : tipo === 'depositar' ? `Suma ${importe} al banco desde esa fecha y el cheque sale de la cartera.`
    : tipo === 'anular' ? 'Sale de la cartera y no se puede usar para pagar. Usalo si se cargó por error.'
    : esPropio(c.tipo) || c.estado === 'endosado'
      ? `Vuelve a deberse su importe (${importe}) en el pago a ${c.proveedor_nombre ?? 'el proveedor'}: primero se descuenta lo que el pago haya dejado a favor y el resto vuelve a los gastos, de lo que vence más tarde a lo que vence antes. Los otros cheques del pago no cambian.`
    : c.estado === 'depositado' ? `Se descuentan ${importe} de ${c.deposito_cuenta_nombre ?? 'la cuenta'} en la fecha del rechazo. Lo de antes no cambia.`
    : 'Sale de la cartera: ya no se puede usar para pagar ni depositar.'

  function guardar() {
    setIntento(true)
    if (error) return
    startTransition(async () => {
      const r = await marcarCheque(
        tipo === 'debitar' ? { accion: 'debitar', id: c.id, fecha }
        : tipo === 'depositar' ? { accion: 'depositar', id: c.id, fecha, cuentaId }
        : tipo === 'rechazar' ? { accion: 'rechazar', id: c.id, fecha, motivo }
        : { accion: 'anular', id: c.id, motivo })
      if (!r.ok) { toast.error(r.error); return }
      toast.success(
        tipo === 'debitar' ? `Cheque N° ${c.numero} debitado · ${importe}`
        : tipo === 'depositar' ? `Cheque N° ${c.numero} depositado en ${cuenta?.nombre ?? 'el banco'}`
        : tipo === 'anular' ? `Cheque N° ${c.numero} anulado`
        : r.data.revertido > 0 ? `Cheque N° ${c.numero} rechazado · vuelven a deberse ${formatearMonedaExacta(r.data.revertido)}`
        : `Cheque N° ${c.numero} rechazado`)
      onClose()
    })
  }

  return (
    <div className="space-y-4">
      <p className="rounded-xl bg-surface2 px-4 py-3 text-sm text-text">
        <span className="font-semibold tabular-nums">{importe}</span>
        <span className="text-muted"> · se cobra el {formatearFecha(c.fecha_cobro)}</span>
        {c.proveedor_nombre && <span className="text-muted"> · a {c.proveedor_nombre}</span>}
        {c.librador && <span className="text-muted"> · de {c.librador}</span>}
      </p>

      <div className="grid gap-4 sm:grid-cols-2">
        {tipo === 'depositar' && (
          <Field label="Banco" obligatorio>
            <select className={`${controlClass} min-h-11 ${intento && !cuenta ? 'border-brand-red' : ''}`} value={cuentaId}
              onChange={e => setCuentaId(e.target.value)} aria-label="Banco donde se deposita">
              <option value="">{bancos.length ? 'Elegí el banco…' : 'No hay cuentas de banco'}</option>
              {bancos.map(b => <option key={b.id} value={b.id}>{b.nombre}{b.unidad ? ` · ${b.unidad}` : ''}</option>)}
            </select>
          </Field>
        )}
        {tipo !== 'anular' && (
          <Field label={tipo === 'debitar' ? 'Fecha del débito' : tipo === 'depositar' ? 'Fecha del depósito' : 'Fecha del rechazo'} obligatorio>
            <DatePicker value={fecha} onChange={setFecha} max={hoy} min={minimo ?? undefined}
              ariaLabel={tipo === 'debitar' ? 'Fecha del débito' : tipo === 'depositar' ? 'Fecha del depósito' : 'Fecha del rechazo'}
              className={`${controlClass} min-h-11`} />
          </Field>
        )}
      </div>

      {tipo !== 'anular' && <AvisoMesCerrado fecha={fecha} />}

      {(tipo === 'rechazar' || tipo === 'anular') && (
        <Field label="Motivo" obligatorio ayuda={tipo === 'rechazar' ? 'Por ejemplo: «sin fondos» o «firma no coincide».' : 'Por ejemplo: «cargado dos veces».'}>
          <input className={`${controlClass} min-h-11`} value={motivo} onChange={e => setMotivo(e.target.value)} maxLength={300} aria-label="Motivo" />
        </Field>
      )}

      <p className={`rounded-xl border px-4 py-3 text-sm ${tipo === 'rechazar' ? 'border-warning bg-warning-bg text-warning' : 'border-border text-muted'}`}>
        {explicacion}
      </p>

      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}

      <div className="flex gap-2">
        <button type="button" onClick={onClose} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2">
          Cancelar
        </button>
        <button type="button" onClick={guardar} disabled={pendiente}
          className={`presionable min-h-11 flex-1 rounded-xl text-sm font-bold hover:opacity-90 disabled:opacity-40 ${tipo === 'rechazar' || tipo === 'anular' ? 'bg-brand-red text-white' : 'bg-accent text-black'}`}>
          {pendiente ? 'Guardando…'
            : tipo === 'debitar' ? 'Marcar debitado'
            : tipo === 'depositar' ? 'Depositar'
            : tipo === 'rechazar' ? 'Marcar rechazado'
            : 'Anular el cheque'}
        </button>
      </div>
    </div>
  )
}
