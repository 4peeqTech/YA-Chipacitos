'use client'

import AvisoMesCerrado from '../../gastos/AvisoMesCerrado'
import { useState, useTransition } from 'react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { AvisoSinConfirmar, useSinConfirmar } from '@/components/ui/SinConfirmar'
import { formatearMonedaExacta } from '@/lib/formato'
import { validarIngreso } from '@/lib/gastos/formas'
import { registrarIngreso } from '../acciones'
import OpcionesCuenta, { AvisoSinSaldoInicial } from './OpcionesCuenta'
import { cuentaOperable, type CuentaPlanIngreso, type CuentaResumen } from './tipos'

interface Props {
  open: boolean
  onClose: () => void
  cuentas: CuentaResumen[]
  /** Cuentas del plan de Pasivo y Patrimonio neto (aportes, préstamos). */
  plan: CuentaPlanIngreso[]
  hoy: string
  /** Si se abre desde el detalle de una cuenta, esa. */
  cuentaSugerida: string | null
}

// T6: plata que entra desde afuera (aporte del socio, préstamo). No es venta ni va al resultado.
// El cuerpo se monta al abrir (Modal no dibuja nada cerrado): arranca limpio cada vez.
export default function ModalIngreso(props: Props) {
  return (
    <Modal open={props.open} onClose={props.onClose} title="Registrar un ingreso" size="lg">
      <Cuerpo {...props} />
    </Modal>
  )
}

function Cuerpo({ onClose, cuentas, plan, hoy, cuentaSugerida }: Props) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const operables = cuentas.filter(cuentaOperable)
  const [destino, setDestino] = useState(operables.some(x => x.id === cuentaSugerida) ? cuentaSugerida! : '')
  const [cuentaPlan, setCuentaPlan] = useState(plan.find(p => p.codigo === '3.2.01.01')?.codigo ?? '')
  const [fecha, setFecha] = useState(hoy)
  const [importe, setImporte] = useState<number | null>(null)
  const [nota, setNota] = useState('')
  const [intento, setIntento] = useState(false)

  const d = operables.find(x => x.id === destino) ?? null
  const pc = plan.find(p => p.codigo === cuentaPlan) ?? null
  const anteriorAlInicial = !!d?.saldo_inicial_fecha && fecha < d.saldo_inicial_fecha
  const error = validarIngreso({ destino: d, cuentaPlan: pc ? { ...pc, imputable: true } : null, importe })
    ?? (anteriorAlInicial ? 'La fecha es anterior al saldo inicial de esa cuenta.' : null)

  const corte = useSinConfirmar('el ingreso quedó registrado', onClose, pendiente)

  function guardar() {
    setIntento(true)
    if (error || !d || !pc || importe == null) return
    startTransition(async () => {
      const r = await corte.llamar(registrarIngreso({ fecha, destino: d.id, importe, cuentaPlan: pc.codigo, nota: nota.trim() || null }))
      if (!r) return
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`Ingreso de ${formatearMonedaExacta(importe)} en ${d.nombre}`)
      onClose()
    })
  }

  return (
    <div className="space-y-4">
      <p className="text-sm text-muted">
        Para la plata que entra desde afuera: un aporte del socio o un préstamo. Suma al saldo de la cuenta y no cuenta como venta.
        Los retiros y las cuotas de un préstamo se cargan como gasto.
      </p>
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Entra en" obligatorio>
          <select className={controlClass} value={destino} onChange={e => setDestino(e.target.value)} aria-label="Cuenta donde entra">
            <OpcionesCuenta cuentas={cuentas} />
          </select>
        </Field>
        <Field label="De dónde viene" obligatorio ayuda="La cuenta del plan: Capital y aportes para un aporte del socio, Préstamos para un préstamo.">
          <select className={controlClass} value={cuentaPlan} onChange={e => setCuentaPlan(e.target.value)} aria-label="Cuenta del plan">
            <option value="">Elegí la cuenta del plan</option>
            {plan.map(p => (
              <option key={p.codigo} value={p.codigo}>{p.codigo} · {p.nombre}</option>
            ))}
          </select>
        </Field>
        <Field label="Fecha" obligatorio>
          <DatePicker value={fecha} onChange={setFecha} max={hoy} min={d?.saldo_inicial_fecha ?? undefined} ariaLabel="Fecha del ingreso" />
        </Field>
        <Field label="Importe" obligatorio>
          <CampoImporte value={importe} onChange={setImporte} ariaLabel="Importe" placeholder="0,00" />
        </Field>
        <AvisoMesCerrado fecha={fecha} className="sm:col-span-2" />
      </div>
      <AvisoSinSaldoInicial cuentas={cuentas} />

      <Field label="Nota" ayuda="Opcional. Por ejemplo: «aporte del socio para pagar sueldos» o «préstamo del Banco Nación, 12 cuotas».">
        <input className={controlClass} value={nota} onChange={e => setNota(e.target.value)} maxLength={300} aria-label="Nota" />
      </Field>

      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}

      <AvisoSinConfirmar estado={corte} />
      <div className="flex gap-2">
        <button type="button" onClick={corte.aviso ? corte.revisarYCerrar : onClose} disabled={corte.revisando} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-40">
          {corte.aviso ? 'Cerrar y revisar' : 'Cancelar'}
        </button>
        <button type="button" onClick={guardar} disabled={pendiente || corte.revisando} className="presionable min-h-11 flex-1 rounded-xl bg-accent text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
          {pendiente ? 'Guardando…' : 'Registrar ingreso'}
        </button>
      </div>
    </div>
  )
}
