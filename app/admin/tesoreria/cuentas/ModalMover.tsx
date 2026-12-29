'use client'

import AvisoMesCerrado from '../../gastos/AvisoMesCerrado'
import { useState, useTransition } from 'react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { ChipGroup } from '@/components/ui/Chip'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { AvisoSinConfirmar, useSinConfirmar } from '@/components/ui/SinConfirmar'
import { formatearMonedaExacta } from '@/lib/formato'
import { TIPOS_MOVIMIENTO, validarMovimiento, type TipoMovimiento } from '@/lib/gastos/formas'
import { registrarMovimiento } from '../acciones'
import OpcionesCuenta, { AvisoSinSaldoInicial } from './OpcionesCuenta'
import { cuentaOperable, type CuentaResumen } from './tipos'

type Tipo = Exclude<TipoMovimiento, 'pago_tarjeta'>

// Qué cuentas tienen sentido de cada lado según el tipo (la base valida igual).
const LADOS: Record<Tipo, { sale: (t: string) => boolean; entra: (t: string) => boolean }> = {
  rendicion_efectivo: { sale: t => t === 'efectivo', entra: t => t === 'efectivo' },
  transferencia: { sale: () => true, entra: () => true },
  deposito: { sale: t => t === 'efectivo', entra: t => t !== 'efectivo' },
  extraccion: { sale: t => t !== 'efectivo', entra: t => t === 'efectivo' },
}

interface Props {
  open: boolean
  onClose: () => void
  cuentas: CuentaResumen[]
  hoy: string
  /** Si se abre desde el detalle de una cuenta, esa sale. */
  origenSugerido: string | null
}

// El cuerpo se monta al abrir (Modal no dibuja nada cerrado): arranca limpio cada vez.
export default function ModalMover(props: Props) {
  return (
    <Modal open={props.open} onClose={props.onClose} title="Transferencia entre cuentas" size="lg">
      <Cuerpo {...props} />
    </Modal>
  )
}

function Cuerpo({ onClose, cuentas, hoy, origenSugerido }: Props) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const operables = cuentas.filter(cuentaOperable)
  const sugerida = operables.find(c => c.id === origenSugerido)
  const [tipo, setTipo] = useState<Tipo>(sugerida && sugerida.tipo !== 'efectivo' ? 'transferencia' : 'rendicion_efectivo')
  const [fecha, setFecha] = useState(hoy)
  const [origen, setOrigen] = useState(sugerida?.id ?? '')
  const [destino, setDestino] = useState('')
  const [importe, setImporte] = useState<number | null>(null)
  const [motivo, setMotivo] = useState('')
  const [intento, setIntento] = useState(false)

  const salen = cuentas.filter(c => LADOS[tipo].sale(c.tipo))
  const entran = cuentas.filter(c => LADOS[tipo].entra(c.tipo))

  // Si el tipo nuevo deja afuera la cuenta elegida, se vacía.
  function cambiarTipo(t: Tipo) {
    setTipo(t)
    if (origen && !operables.some(c => c.id === origen && LADOS[t].sale(c.tipo))) setOrigen('')
    if (destino && !operables.some(c => c.id === destino && LADOS[t].entra(c.tipo))) setDestino('')
  }

  const o = operables.find(c => c.id === origen) ?? null
  const d = operables.find(c => c.id === destino) ?? null
  const error = validarMovimiento({ tipo, origen: o, destino: d, importe })

  const cerrar = onClose
  const corte = useSinConfirmar('la transferencia quedó registrada', onClose, pendiente)

  function guardar() {
    setIntento(true)
    if (error || !o || !d || importe == null) return
    startTransition(async () => {
      const r = await corte.llamar(registrarMovimiento({ fecha, origen: o.id, destino: d.id, importe, tipo, motivo: motivo.trim() || null }))
      if (!r) return
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`Listo: ${formatearMonedaExacta(importe)} de ${o.nombre} a ${d.nombre}`)
      cerrar()
    })
  }

  return (
      <div className="space-y-4">
        <Field label="Qué es" ayuda={TIPOS_MOVIMIENTO[tipo].ayuda}>
          <ChipGroup
            opciones={(Object.keys(TIPOS_MOVIMIENTO) as Tipo[]).map(t => ({ value: t, label: TIPOS_MOVIMIENTO[t].etiqueta }))}
            value={tipo}
            onChange={cambiarTipo}
          />
        </Field>
        <div className="grid gap-4 sm:grid-cols-2">
          <Field label="Sale de" obligatorio>
            <select className={controlClass} value={origen} onChange={e => setOrigen(e.target.value)} aria-label="Sale de">
              <OpcionesCuenta cuentas={salen} />
            </select>
          </Field>
          <Field label="Entra en" obligatorio>
            <select className={controlClass} value={destino} onChange={e => setDestino(e.target.value)} aria-label="Entra en">
              <OpcionesCuenta cuentas={entran} />
            </select>
          </Field>
          <Field label="Importe" obligatorio>
            <CampoImporte value={importe} onChange={setImporte} ariaLabel="Importe" placeholder="0,00" />
          </Field>
          <Field label="Fecha" obligatorio>
            <DatePicker value={fecha} onChange={setFecha} max={hoy} ariaLabel="Fecha del movimiento" />
          </Field>
          <AvisoMesCerrado fecha={fecha} className="sm:col-span-2" />
        </div>
        <Field label="Detalle" ayuda="Opcional. Por ejemplo: «rendición del viernes» o «para pagar a GLOBAL».">
          <input className={controlClass} value={motivo} onChange={e => setMotivo(e.target.value)} maxLength={300} aria-label="Detalle" />
        </Field>

        {o && d && importe != null && importe > 0 && o.id !== d.id && o.saldo != null && d.saldo != null && (
          <p className="rounded-xl border border-border bg-surface2 px-4 py-3 text-sm text-muted">
            <span className="font-medium text-text">{o.nombre}</span> queda en{' '}
            <span className={`font-semibold tabular-nums ${o.saldo - importe < 0 ? 'text-brand-red' : 'text-text'}`}>{formatearMonedaExacta(o.saldo - importe)}</span>
            {' '}y <span className="font-medium text-text">{d.nombre}</span> en{' '}
            <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(d.saldo + importe)}</span>.
          </p>
        )}
        {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}
        {operables.length < 2 && (
          <p className="text-sm text-warning">Para transferir entre cuentas hacen falta dos cuentas con saldo inicial.</p>
        )}
        <AvisoSinSaldoInicial cuentas={[...salen, ...entran]} />

        <AvisoSinConfirmar estado={corte} />
        <div className="flex gap-2">
          <button type="button" onClick={corte.aviso ? corte.revisarYCerrar : cerrar} disabled={corte.revisando} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-40">
            {corte.aviso ? 'Cerrar y revisar' : 'Cancelar'}
          </button>
          <button type="button" onClick={guardar} disabled={pendiente || corte.revisando} className="presionable min-h-11 flex-1 rounded-xl bg-accent text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
            {pendiente ? 'Guardando…' : 'Guardar'}
          </button>
        </div>
      </div>
  )
}
