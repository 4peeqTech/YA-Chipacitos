'use client'

import { useState, useTransition } from 'react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { ChipGroup } from '@/components/ui/Chip'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { formatearMonedaExacta } from '@/lib/formato'
import { cargarChequeCartera } from '../acciones'

interface Props {
  open: boolean
  hoy: string
  onClose: () => void
}

// Provisorio hasta G7: los cheques de terceros van a entrar con «Registrar cobro».
export default function ModalCartera(props: Props) {
  return (
    <Modal open={props.open} onClose={props.onClose} title="Cargar cheque a la cartera" size="lg" pantallaCompletaMobile>
      <Cuerpo {...props} />
    </Modal>
  )
}

function Cuerpo({ hoy, onClose }: Props) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const [tipo, setTipo] = useState<'terceros' | 'echeq_terceros'>('terceros')
  const [numero, setNumero] = useState('')
  const [banco, setBanco] = useState('')
  const [librador, setLibrador] = useState('')
  const [cuit, setCuit] = useState('')
  const [importe, setImporte] = useState<number | null>(null)
  const [emision, setEmision] = useState('')
  const [cobro, setCobro] = useState(hoy)
  const [nota, setNota] = useState('')
  const [intento, setIntento] = useState(false)

  const error =
    !numero.trim() ? 'Poné el número del cheque.'
    : !banco.trim() ? 'Poné el banco del cheque.'
    : !(importe != null && importe > 0) ? 'Poné el importe.'
    : !cobro ? 'Poné la fecha de cobro.'
    : emision && cobro < emision ? 'La fecha de cobro no puede ser anterior a la de emisión.'
    : null
  const marca = (falta: boolean) => (intento && falta ? 'border-brand-red' : '')

  function guardar() {
    setIntento(true)
    if (error || importe == null) return
    startTransition(async () => {
      const r = await cargarChequeCartera({
        tipo, numero, banco, librador: librador.trim() || null, cuitLibrador: cuit.trim() || null,
        importe, fechaEmision: emision || null, fechaCobro: cobro, nota: nota.trim() || null,
      })
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`Cheque N° ${numero.trim()} en la cartera · ${formatearMonedaExacta(importe)}`)
      onClose()
    })
  }

  return (
    <div className="space-y-4">
      <p className="text-sm text-muted">
        Un cheque que te dio un cliente. Queda en la cartera para pagarle a un proveedor o depositarlo. Cuando esté Registrar cobro, va a entrar desde ahí.
      </p>
      <Field label="Tipo" obligatorio>
        <ChipGroup opciones={[{ value: 'terceros', label: 'Cheque' }, { value: 'echeq_terceros', label: 'E-Cheq' }]} value={tipo} onChange={setTipo} />
      </Field>
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Número" obligatorio>
          <input className={`${controlClass} min-h-11 ${marca(!numero.trim())}`} value={numero} onChange={e => setNumero(e.target.value)}
            maxLength={40} inputMode="numeric" aria-label="Número del cheque" />
        </Field>
        <Field label="Banco" obligatorio>
          <input className={`${controlClass} min-h-11 ${marca(!banco.trim())}`} value={banco} onChange={e => setBanco(e.target.value)}
            maxLength={80} aria-label="Banco del cheque" />
        </Field>
        <Field label="Librador" ayuda="Quién firmó el cheque.">
          <input className={`${controlClass} min-h-11`} value={librador} onChange={e => setLibrador(e.target.value)} maxLength={120} aria-label="Librador" />
        </Field>
        <Field label="CUIT del librador">
          <input className={`${controlClass} min-h-11`} value={cuit} onChange={e => setCuit(e.target.value)} maxLength={20} inputMode="numeric" aria-label="CUIT del librador" />
        </Field>
        <Field label="Importe" obligatorio>
          <CampoImporte value={importe} onChange={setImporte} ariaLabel="Importe del cheque" placeholder="0,00"
            className={`${controlClass} min-h-11 text-right font-semibold tabular-nums ${marca(!(importe != null && importe > 0))}`} />
        </Field>
        <Field label="Fecha de cobro" obligatorio>
          <DatePicker value={cobro} onChange={setCobro} min={emision || undefined} ariaLabel="Fecha de cobro" className={`${controlClass} min-h-11`} />
        </Field>
        <Field label="Fecha de emisión" ayuda="Opcional.">
          <DatePicker value={emision} onChange={setEmision} max={cobro || undefined} ariaLabel="Fecha de emisión" className={`${controlClass} min-h-11`} />
        </Field>
        <Field label="Nota" ayuda="Opcional. Por ejemplo, de qué cobro es.">
          <input className={`${controlClass} min-h-11`} value={nota} onChange={e => setNota(e.target.value)} maxLength={300} aria-label="Nota del cheque" />
        </Field>
      </div>

      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}

      <div className="sticky bottom-0 -mx-4 grid grid-cols-2 gap-2 border-t border-border bg-surface px-4 py-3 sm:static sm:mx-0 sm:flex sm:justify-end sm:bg-transparent sm:px-0 sm:pb-0">
        <button type="button" onClick={onClose} className="presionable min-h-11 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2">
          Cancelar
        </button>
        <button type="button" onClick={guardar} disabled={pendiente}
          className="presionable min-h-11 rounded-xl bg-accent px-5 text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
          {pendiente ? 'Guardando…' : 'Cargar a la cartera'}
        </button>
      </div>
    </div>
  )
}
