'use client'

import { useRef, useState, useTransition } from 'react'
import { useRouter } from 'next/navigation'
import { IconCamera, IconPlus, IconReceipt, IconX } from '@tabler/icons-react'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import SelectorMes from '@/components/ui/SelectorMes'
import { ChipGroup } from '@/components/ui/Chip'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { AvisoSinConfirmar, useSinConfirmar } from '@/components/ui/SinConfirmar'
import { createClient } from '@/lib/supabase/client'
import { BUCKET_COMPROBANTES } from '@/lib/gastos/comprobante'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { nombrePeriodo } from '@/lib/gastos/periodos'
import AvisoMesCerrado from '@/app/admin/gastos/AvisoMesCerrado'
import CampoCuenta from '@/app/admin/gastos/CampoCuenta'
import type { CuentaPlan } from '@/lib/gastos/plan'
import { anularGastoLocal, cargarGastoLocal } from './acciones'

/** Un renglón de gastos_local_listar. */
export interface GastoLocal {
  id: string
  fecha: string
  monto: number
  estado: string
  detalle: string
  origen: string
  cargado_por: string | null
  mio: boolean
  con_ticket: boolean
  clasificado: boolean
}

const $ = formatearMonedaExacta
const botonPrim = 'presionable inline-flex min-h-11 items-center justify-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-bold text-black hover:opacity-90 disabled:opacity-40'
const botonSec = 'presionable inline-flex min-h-11 items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-40'
const MAX_MB = 10

export default function GastosLocalClient({ local, mes, mesHoy, hoy, cuentas, gastos, errorCarga }: {
  local: string
  cuentas: CuentaPlan[]
  mes: string
  mesHoy: string
  hoy: string
  gastos: GastoLocal[]
  errorCarga: string | null
}) {
  const router = useRouter()
  const [cargando, startNav] = useTransition()
  const [nuevo, setNuevo] = useState(false)
  const [anulando, setAnulando] = useState<GastoLocal | null>(null)
  const vigentes = gastos.filter(g => g.estado !== 'Anulado')
  const total = vigentes.reduce((s, g) => s + g.monto, 0)

  return (
    <div className="space-y-4 p-4">
      <div className="flex flex-wrap items-start justify-between gap-3">
        <div className="min-w-0">
          <h1 className="font-syne text-xl font-bold text-text">Gastos del local</h1>
          <p className="text-sm text-muted">Los gastos de {local}: cargalos con su ticket y su tipo de gasto. Administración los revisa y paga los que no se pagaron con la caja.</p>
        </div>
        <button type="button" onClick={() => setNuevo(true)} className={`${botonPrim} w-full sm:w-auto`}>
          <IconPlus size={18} aria-hidden /> Cargar gasto
        </button>
      </div>

      <SelectorMes mes={mes} max={mesHoy} ocupado={cargando}
        onElegir={m => startNav(() => router.push(`?mes=${m}`, { scroll: false }))} leyenda="Tocá un mes para ir directo." />

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      <p className="text-sm text-muted">
        En {nombrePeriodo(mes)}: <b className="tabular-nums text-text">{$(total)}</b> en {vigentes.length === 1 ? '1 gasto' : `${vigentes.length} gastos`}.
      </p>

      {!errorCarga && gastos.length === 0 && (
        <p className="rounded-2xl border border-border px-4 py-6 text-center text-sm text-muted">No hay gastos cargados en {nombrePeriodo(mes)}.</p>
      )}

      <ul className={`space-y-2 transition-opacity ${cargando ? 'opacity-60' : ''}`}>
        {gastos.map(g => {
          const anulado = g.estado === 'Anulado'
          return (
            <li key={g.id} className={`space-y-2 rounded-2xl border border-border bg-surface p-4 ${anulado ? 'opacity-60' : ''}`}>
              <div className="flex items-start justify-between gap-3">
                <p className="min-w-0 whitespace-pre-line text-sm font-semibold text-text">{g.detalle}</p>
                <p className={`shrink-0 text-sm font-bold tabular-nums ${anulado ? 'text-muted line-through' : 'text-text'}`}>{$(g.monto)}</p>
              </div>
              <p className="flex flex-wrap items-center gap-x-2 gap-y-1 text-xs text-muted">
                <span>{formatearFecha(g.fecha)}</span>
                {g.cargado_por && <span>· {g.cargado_por}</span>}
                {g.con_ticket && <span className="inline-flex items-center gap-1">· <IconReceipt size={13} aria-hidden /> con ticket</span>}
                {!anulado && g.estado === 'Pendiente de pago' && <span className="rounded-full bg-surface2 px-2 py-0.5 font-semibold text-text">Sin pagar</span>}
                {!anulado && g.estado === 'Parcial' && <span className="rounded-full bg-surface2 px-2 py-0.5 font-semibold text-text">Pago parcial</span>}
                {anulado ? <span className="rounded-full bg-surface2 px-2 py-0.5 font-bold uppercase text-muted">Anulado</span>
                  : g.clasificado ? <span className="rounded-full bg-success/10 px-2 py-0.5 font-semibold text-success">Revisado</span>
                  : <span className="rounded-full bg-warning-bg px-2 py-0.5 font-semibold text-warning">A revisar por Administración</span>}
              </p>
              {g.mio && !anulado && !g.clasificado && (
                <button type="button" onClick={() => setAnulando(g)} className={`${botonSec} w-full sm:w-auto`}>Anular</button>
              )}
            </li>
          )
        })}
      </ul>

      <Modal open={nuevo} onClose={() => setNuevo(false)} title="Cargar gasto" size="lg" pantallaCompletaMobile>
        {nuevo && <FormGasto local={local} hoy={hoy} cuentas={cuentas} onClose={() => setNuevo(false)} />}
      </Modal>
      <Modal open={!!anulando} onClose={() => setAnulando(null)} title="Anular el gasto">
        {anulando && <FormAnular gasto={anulando} onClose={() => setAnulando(null)} />}
      </Modal>
    </div>
  )
}

function FormGasto({ local, hoy, cuentas, onClose }: { local: string; hoy: string; cuentas: CuentaPlan[]; onClose: () => void }) {
  const toast = useToast()
  const router = useRouter()
  const [pendiente, startTransition] = useTransition()
  const [fecha, setFecha] = useState(hoy)
  const [monto, setMonto] = useState<number | null>(null)
  const [detalle, setDetalle] = useState('')
  const [proveedor, setProveedor] = useState('')
  const [comprobante, setComprobante] = useState<'ticket' | 'sin_factura'>('ticket')
  const [numero, setNumero] = useState('')
  const [motivoSin, setMotivoSin] = useState('')
  const [foto, setFoto] = useState<File | null>(null)
  const [cuenta, setCuenta] = useState('')
  const [pagado, setPagado] = useState<'si' | 'no'>('si')
  const [intento, setIntento] = useState(false)
  const input = useRef<HTMLInputElement>(null)

  const error = !monto || monto <= 0 ? 'Poné el monto.'
    : !detalle.trim() ? 'Contá qué se compró o qué se pagó.'
    : !cuenta ? 'Elegí el tipo de gasto.'
    : foto && foto.size > MAX_MB * 1024 * 1024 ? `La foto pesa más de ${MAX_MB} MB.`
    : null

  const corte = useSinConfirmar('el gasto quedó cargado', onClose, pendiente)

  function guardar() {
    setIntento(true)
    if (error || monto == null) return
    startTransition(async () => {
      let ticket: string | null = null
      if (foto) {
        const ext = (foto.name.split('.').pop() ?? 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '') || 'jpg'
        const dir = local.normalize('NFD').replace(/[^a-zA-Z0-9]+/g, '_')
        const ruta = `locales/${dir}/ticket-${Date.now()}-${Math.random().toString(36).slice(2, 7)}.${ext}`
        const { error: e } = await createClient().storage.from(BUCKET_COMPROBANTES).upload(ruta, foto, { upsert: false })
        if (e) { toast.error('No se pudo subir la foto del ticket. Probá de nuevo.'); return }
        ticket = ruta
      }
      const r = await corte.llamar(cargarGastoLocal({
        fecha, monto, detalle: detalle.trim(), proveedor: proveedor.trim() || null, comprobante,
        numero: comprobante === 'ticket' ? numero.trim() || null : null,
        motivoSin: comprobante === 'sin_factura' ? motivoSin.trim() || null : null, ticket,
        cuenta, pagado: pagado === 'si',
      }))
      if (!r) return
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`Gasto de ${$(monto)} cargado`)
      onClose()
      // Por si el refresh() del servidor tarda: se vio dos veces la lista vieja después de guardar (QA 20-12).
      router.refresh()
    })
  }

  return (
    <div className="space-y-4">
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Monto" obligatorio>
          <CampoImporte value={monto} onChange={setMonto} ariaLabel="Monto" placeholder="0,00" autoFocus />
        </Field>
        <Field label="Fecha" obligatorio>
          <DatePicker value={fecha} onChange={setFecha} max={hoy} ariaLabel="Fecha del gasto" />
        </Field>
        <AvisoMesCerrado fecha={fecha} className="sm:col-span-2" />
      </div>
      <Field label="Qué se compró o qué se pagó" obligatorio ayuda="Por ejemplo: «arreglo de la canilla» o «servilletas y bolsas».">
        <input className={`${controlClass} min-h-11`} value={detalle} onChange={e => setDetalle(e.target.value)} maxLength={300} aria-label="Qué se compró o qué se pagó" />
      </Field>
      <Field label="Tipo de gasto" obligatorio ayuda="Buscalo por nombre. Administración lo revisa y lo puede cambiar.">
        <CampoCuenta cuentas={cuentas} value={cuenta} onChange={setCuenta} invalido={intento && !cuenta} placeholder="Elegí el tipo de gasto…" />
      </Field>
      <Field label="¿Ya se pagó con la plata de la caja?">
        <ChipGroup opciones={[{ value: 'si' as const, label: `Sí, con la caja de ${local}` }, { value: 'no' as const, label: 'No, lo paga Administración' }]}
          value={pagado} onChange={setPagado} />
      </Field>
      <Field label="A quién" ayuda="Opcional: el negocio o la persona.">
        <input className={`${controlClass} min-h-11`} value={proveedor} onChange={e => setProveedor(e.target.value)} maxLength={120} aria-label="A quién" />
      </Field>
      <Field label="Comprobante">
        <ChipGroup opciones={[{ value: 'ticket', label: 'Ticket o factura' }, { value: 'sin_factura', label: 'No hay ticket' }]}
          value={comprobante} onChange={v => setComprobante(v as 'ticket' | 'sin_factura')} />
      </Field>
      {comprobante === 'ticket' ? (
        <div className="space-y-3">
          <Field label="Número" ayuda="Opcional.">
            <input className={`${controlClass} min-h-11`} value={numero} onChange={e => setNumero(e.target.value)} maxLength={40} aria-label="Número del ticket" inputMode="numeric" />
          </Field>
          <input ref={input} type="file" accept="image/*,application/pdf" capture="environment" className="sr-only" aria-label="Foto del ticket"
            onChange={e => setFoto(e.target.files?.[0] ?? null)} />
          {foto ? (
            <p className="flex items-center justify-between gap-2 rounded-xl border border-border px-3 py-2 text-sm text-text">
              <span className="min-w-0 truncate"><IconReceipt size={15} className="mr-1 inline" aria-hidden />{foto.name}</span>
              <button type="button" onClick={() => { setFoto(null); if (input.current) input.current.value = '' }} aria-label="Sacar la foto"
                className="presionable flex size-9 shrink-0 items-center justify-center rounded-lg text-muted hover:bg-surface2 hover:text-text">
                <IconX size={16} aria-hidden />
              </button>
            </p>
          ) : (
            <button type="button" onClick={() => input.current?.click()} className={`${botonSec} w-full`}>
              <IconCamera size={18} aria-hidden /> Sacar foto del ticket
            </button>
          )}
        </div>
      ) : (
        <Field label="Por qué no hay ticket" ayuda="Opcional.">
          <input className={`${controlClass} min-h-11`} value={motivoSin} onChange={e => setMotivoSin(e.target.value)} maxLength={300} aria-label="Por qué no hay ticket" />
        </Field>
      )}

      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}
      <AvisoSinConfirmar estado={corte} />
      <div className="flex gap-2">
        <button type="button" onClick={corte.aviso ? corte.revisarYCerrar : onClose} disabled={corte.revisando} className={`${botonSec} flex-1`}>{corte.aviso ? 'Cerrar y revisar' : 'Cancelar'}</button>
        <button type="button" onClick={guardar} disabled={pendiente || corte.revisando} className={`${botonPrim} flex-1`}>
          {pendiente ? 'Guardando…' : 'Guardar'}
        </button>
      </div>
    </div>
  )
}

function FormAnular({ gasto, onClose }: { gasto: GastoLocal; onClose: () => void }) {
  const toast = useToast()
  const router = useRouter()
  const [pendiente, startTransition] = useTransition()
  const [motivo, setMotivo] = useState('')
  const [intento, setIntento] = useState(false)

  function anular() {
    setIntento(true)
    if (!motivo.trim()) return
    startTransition(async () => {
      const r = await anularGastoLocal(gasto.id, motivo)
      if (!r.ok) { toast.error(r.error); return }
      toast.success('Gasto anulado')
      onClose()
      // Por si el refresh() del servidor tarda: se vio dos veces la lista vieja después de guardar (QA 20-12).
      router.refresh()
    })
  }

  return (
    <div className="space-y-4">
      <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">
        «{gasto.detalle.split('\n')[0]}», {$(gasto.monto)}: deja de contar y la plata vuelve a la caja. Queda registrado con el motivo.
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
