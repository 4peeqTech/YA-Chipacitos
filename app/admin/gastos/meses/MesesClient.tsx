'use client'

import { useState, useTransition } from 'react'
import Link from 'next/link'
import { IconAlertTriangle, IconLock, IconLockOpen } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import EstadoBadge from '@/components/ui/EstadoBadge'
import HistorialCambios from '@/components/ui/HistorialCambios'
import Modal from '@/components/ui/Modal'
import { Field, controlClass } from '@/components/ui/Field'
import { useConfirmar, useToast } from '@/components/ui/ProveedorUI'
import { formatearFecha } from '@/lib/formato'
import { mesQueSigue, nombrePeriodo, periodoDe } from '@/lib/gastos/periodos'
import { cerrarMes, reabrirMes } from '../acciones'
import { olvidarMesesCerrados } from '../AvisoMesCerrado'

export interface MesFila {
  periodo: string
  estado: string
  cerrado_por_nombre: string | null
  cerrado_en: string | null
  reabierto_por_nombre: string | null
  reabierto_en: string | null
  motivo: string | null
  en_espera: number
  cambios_fudo: number
  sin_cuenta: number
  gastos: number
}

const ETIQUETAS_HISTORIAL: Record<string, string> = {
  estado: 'Estado', cerrado_por: 'Lo cerró', cerrado_en: 'Cerrado el', reabierto_por: 'Lo reabrió', reabierto_en: 'Reabierto el', motivo: 'Motivo',
}

const mayuscula = (s: string) => s.charAt(0).toUpperCase() + s.slice(1)
const cuando = (iso: string | null) => (iso ? formatearFecha(iso.slice(0, 10)) : '')
const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`

/** Lo que conviene revisar antes de cerrar (no impide cerrar). */
function pendientes(m: MesFila): string[] {
  const p: string[] = []
  if (m.en_espera > 0) p.push(`${plural(m.en_espera, 'gasto de Fudo', 'gastos de Fudo')} en espera`)
  if (m.cambios_fudo > 0) p.push(`${plural(m.cambios_fudo, 'cambio de Fudo', 'cambios de Fudo')} sin aplicar`)
  if (m.sin_cuenta > 0) p.push(`${plural(m.sin_cuenta, 'gasto', 'gastos')} sin cuenta`)
  return p
}

export default function MesesClient({ meses, errorCarga, puedeCerrar, hoy }: {
  meses: MesFila[]
  errorCarga: string | null
  puedeCerrar: boolean
  hoy: string
}) {
  const toast = useToast()
  const confirmar = useConfirmar()
  const [, startTransition] = useTransition()
  const [ocupado, setOcupado] = useState<string | null>(null)
  const [reabrir, setReabrir] = useState<MesFila | null>(null)
  const actual = periodoDe(hoy)
  const siguiente = mesQueSigue(meses, actual)

  function pedirCierre(m: MesFila) {
    const p = pendientes(m)
    const nombre = nombrePeriodo(m.periodo)
    confirmar({
      titulo: `Cerrar ${nombre}`,
      mensaje: (
        <div className="space-y-2">
          {p.length > 0 && (
            <p className="rounded-xl border border-warning bg-warning-bg px-3 py-2 font-medium text-warning">
              Quedan cosas por revisar: {p.join(' · ')}. Podés cerrar igual.
            </p>
          )}
          {m.periodo === actual && <p>{mayuscula(nombre)} todavía no terminó.</p>}
          <p>Con el mes cerrado nadie carga, cambia, anula ni paga nada con fecha de {nombre}. Si hace falta, se reabre con un motivo.</p>
        </div>
      ),
      textoConfirmar: 'Cerrar el mes',
      onConfirmar: () => {
        setOcupado(m.periodo)
        startTransition(async () => {
          const r = await cerrarMes(m.periodo)
          setOcupado(null)
          if (!r.ok) { toast.error(r.error); return }
          olvidarMesesCerrados()
          toast.success(r.data.enEspera > 0
            ? `${mayuscula(nombre)} cerrado · ${plural(r.data.enEspera, 'gasto de Fudo queda', 'gastos de Fudo quedan')} en espera`
            : `${mayuscula(nombre)} cerrado`)
        })
      },
    })
  }

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconLock}
        titulo="Cerrar mes"
        descripcion="Cuando un mes está cerrado, nadie carga ni cambia gastos, pagos ni cobros de ese mes."
        acciones={<AyudaLink seccion="admin" ancla="gastos-cerrar-mes" />}
      />

      <p className="max-w-3xl text-sm text-muted">
        Los números de un mes que ya se pasó al contador no cambian solos. Si hace falta corregir algo, se reabre con un motivo y queda en el historial.
        Lo que trae Fudo de un mes cerrado queda <b className="text-text">en espera</b> y se elige a qué mes va desde{' '}
        <Link href="/admin/gastos?estado=espera" className="font-semibold text-text underline decoration-2 underline-offset-4">Gastos › En espera</Link>.
      </p>

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}
      {!puedeCerrar && !errorCarga && (
        <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">
          Podés ver qué meses están cerrados. Para cerrar o reabrir hace falta el permiso «Cerrar y reabrir meses».
        </p>
      )}

      <ul className="divide-y divide-border overflow-hidden rounded-2xl border border-border bg-surface">
        {meses.map(m => {
          const cerrado = m.estado === 'cerrado'
          const p = pendientes(m)
          return (
            <li key={m.periodo} className="flex flex-col gap-3 px-4 py-4 sm:flex-row sm:items-start sm:justify-between">
              <div className="min-w-0 space-y-1">
                <p className="flex flex-wrap items-center gap-2 font-semibold text-text">
                  {mayuscula(nombrePeriodo(m.periodo))}
                  <EstadoBadge dominio="periodos" estado={cerrado ? 'cerrado' : 'abierto'} />
                  {m.periodo === actual && <span className="text-xs font-medium text-muted">mes actual</span>}
                </p>
                <p className="text-sm text-muted">
                  {cerrado
                    ? <>Lo cerró {m.cerrado_por_nombre ?? 'alguien'} el {cuando(m.cerrado_en)}</>
                    : <>{plural(m.gastos, 'gasto', 'gastos')}</>}
                  {m.reabierto_en && (
                    <> · {cerrado ? 'antes lo reabrió' : 'lo reabrió'} {m.reabierto_por_nombre ?? 'alguien'} el {cuando(m.reabierto_en)}{m.motivo ? <>: «{m.motivo}»</> : null}</>
                  )}
                </p>
                {p.length > 0 && (
                  <p className="flex items-start gap-1.5 text-sm font-medium text-warning">
                    <IconAlertTriangle size={15} className="mt-0.5 shrink-0" aria-hidden />
                    <span>{cerrado ? 'Pendiente' : 'Antes de cerrar'}: {p.join(' · ')}</span>
                  </p>
                )}
                {(m.cerrado_en || m.reabierto_en) && (
                  <HistorialCambios tabla="periodos" registroId={m.periodo} etiquetas={ETIQUETAS_HISTORIAL}
                    valores={{ estado: v => (v === 'cerrado' ? 'Cerrado' : 'Abierto') }} />
                )}
              </div>
              {puedeCerrar && (
                <div className="shrink-0">
                  {cerrado ? (
                    <button type="button" onClick={() => setReabrir(m)} disabled={ocupado != null}
                      className="presionable inline-flex min-h-11 w-full items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-40 sm:w-auto">
                      <IconLockOpen size={16} aria-hidden /> Reabrir
                    </button>
                  ) : (
                    <button type="button" onClick={() => pedirCierre(m)} disabled={ocupado != null}
                      className={`presionable inline-flex min-h-11 w-full items-center justify-center gap-1.5 rounded-xl px-4 text-sm font-semibold disabled:opacity-40 sm:w-auto ${
                        m.periodo === siguiente ? 'bg-accent text-black hover:opacity-90' : 'border border-border text-text hover:bg-surface2'}`}>
                      <IconLock size={16} aria-hidden /> {ocupado === m.periodo ? 'Cerrando…' : 'Cerrar mes'}
                    </button>
                  )}
                </div>
              )}
            </li>
          )
        })}
      </ul>

      <ModalReabrir mes={reabrir} onClose={() => setReabrir(null)} />
    </div>
  )
}

function ModalReabrir({ mes, onClose }: { mes: MesFila | null; onClose: () => void }) {
  return (
    <Modal open={!!mes} onClose={onClose} title={mes ? `Reabrir ${nombrePeriodo(mes.periodo)}` : ''}>
      {mes && <CuerpoReabrir mes={mes} onClose={onClose} />}
    </Modal>
  )
}

function CuerpoReabrir({ mes, onClose }: { mes: MesFila; onClose: () => void }) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const [motivo, setMotivo] = useState('')
  const [intento, setIntento] = useState(false)
  const nombre = nombrePeriodo(mes.periodo)

  function guardar() {
    setIntento(true)
    if (!motivo.trim()) return
    startTransition(async () => {
      const r = await reabrirMes(mes.periodo, motivo)
      if (!r.ok) { toast.error(r.error); return }
      olvidarMesesCerrados()
      toast.success(`${mayuscula(nombre)} reabierto`)
      onClose()
    })
  }

  return (
    <div className="space-y-4">
      <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">
        Mientras esté abierto se pueden cargar y cambiar gastos, pagos y cobros de {nombre}. Queda en el historial quién lo reabrió y por qué.
        Los cambios de Fudo que estaban esperando se aplican en la próxima actualización.
      </p>
      <Field label="Motivo" obligatorio ayuda="Por ejemplo: «llegó tarde la factura de la luz».">
        <input className={`${controlClass} min-h-11 ${intento && !motivo.trim() ? 'border-brand-red' : ''}`} value={motivo}
          onChange={e => setMotivo(e.target.value)} maxLength={300} aria-label="Motivo" autoFocus />
      </Field>
      {intento && !motivo.trim() && <p role="alert" className="text-sm font-medium text-brand-red">Contá por qué se reabre el mes.</p>}
      <div className="flex gap-2">
        <button type="button" onClick={onClose} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2">
          Cancelar
        </button>
        <button type="button" onClick={guardar} disabled={pendiente}
          className="presionable min-h-11 flex-1 rounded-xl bg-accent text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
          {pendiente ? 'Reabriendo…' : 'Reabrir el mes'}
        </button>
      </div>
    </div>
  )
}
