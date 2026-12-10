'use client'

import { useState, useTransition, type ReactNode } from 'react'
import Link from 'next/link'
import { IconAlertTriangle, IconLock, IconLockOpen, IconMessageQuestion } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import EstadoBadge from '@/components/ui/EstadoBadge'
import HistorialCambios from '@/components/ui/HistorialCambios'
import Modal from '@/components/ui/Modal'
import { Field, controlClass } from '@/components/ui/Field'
import { useConfirmar, useToast } from '@/components/ui/ProveedorUI'
import { formatearFecha } from '@/lib/formato'
import { mesQueSigue, nombrePeriodo, periodoDe } from '@/lib/gastos/periodos'
import { cancelarPedidoReabrir, cerrarMes, pedirReabrirMes, reabrirMes, responderPedidoReabrir } from '../acciones'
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
  // G9: el pedido para reabrir pendiente, o el último que no se aceptó mientras siga cerrado.
  pedido_id: string | null
  pedido_estado: string | null
  pedido_motivo: string | null
  pedido_por_nombre: string | null
  pedido_en: string | null
  pedido_mio: boolean | null
  pedido_respuesta: string | null
  pedido_respondido_por_nombre: string | null
  pedido_respondido_en: string | null
}

const ETIQUETAS_HISTORIAL: Record<string, string> = {
  estado: 'Estado', cerrado_por: 'Lo cerró', cerrado_en: 'Cerrado el', reabierto_por: 'Lo reabrió', reabierto_en: 'Reabierto el', motivo: 'Motivo',
}

const mayuscula = (s: string) => s.charAt(0).toUpperCase() + s.slice(1)
const cuando = (iso: string | null) => (iso ? formatearFecha(iso.slice(0, 10)) : '')
const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`
const botonSec = 'presionable inline-flex min-h-11 w-full items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-40 sm:w-auto'
const botonPrim = 'presionable inline-flex min-h-11 w-full items-center justify-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-semibold text-black hover:opacity-90 disabled:opacity-40 sm:w-auto'

/** Lo que conviene revisar antes de cerrar (no impide cerrar). */
function pendientes(m: MesFila): string[] {
  const p: string[] = []
  if (m.en_espera > 0) p.push(`${plural(m.en_espera, 'gasto de Fudo', 'gastos de Fudo')} en espera`)
  if (m.cambios_fudo > 0) p.push(`${plural(m.cambios_fudo, 'cambio de Fudo', 'cambios de Fudo')} sin aplicar`)
  if (m.sin_cuenta > 0) p.push(`${plural(m.sin_cuenta, 'gasto', 'gastos')} sin cuenta`)
  return p
}

/** Qué modal de motivo está abierto. */
type Motivo =
  | { tipo: 'reabrir'; mes: MesFila }
  | { tipo: 'pedir'; mes: MesFila }
  | { tipo: 'no_reabrir'; mes: MesFila }

export default function MesesClient({ meses, errorCarga, puedeCerrar, puedeReabrir, hoy }: {
  meses: MesFila[]
  errorCarga: string | null
  /** Admin con «Cerrar meses»: cierra y pide que reabran. */
  puedeCerrar: boolean
  /** «Reabrir meses» (el dueño): reabre y responde los pedidos. */
  puedeReabrir: boolean
  hoy: string
}) {
  const toast = useToast()
  const confirmar = useConfirmar()
  const [, startTransition] = useTransition()
  const [ocupado, setOcupado] = useState<string | null>(null)
  const [motivo, setMotivo] = useState<Motivo | null>(null)
  const actual = periodoDe(hoy)
  const siguiente = puedeCerrar ? mesQueSigue(meses, actual) : null
  const pedidos = meses.filter(m => m.pedido_estado === 'pendiente')
  // A quien reabre, los pedidos primero.
  const lista = puedeReabrir
    ? [...pedidos, ...meses.filter(m => m.pedido_estado !== 'pendiente')]
    : meses

  function correr(m: MesFila, accion: () => Promise<{ ok: boolean; error?: string }>, exito: string) {
    setOcupado(m.periodo)
    startTransition(async () => {
      const r = await accion()
      setOcupado(null)
      if (!r.ok) { toast.error(r.error ?? 'No se pudo.'); return }
      olvidarMesesCerrados()
      toast.success(exito)
    })
  }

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
          <p>Con el mes cerrado nadie carga, cambia, anula ni paga nada con fecha de {nombre}. Para corregir algo después, hay que pedir que lo reabran.</p>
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

  function aceptarPedido(m: MesFila) {
    const nombre = nombrePeriodo(m.periodo)
    confirmar({
      titulo: `Reabrir ${nombre}`,
      mensaje: <p>Se reabre con el motivo del pedido: «{m.pedido_motivo}». Le avisamos a {m.pedido_por_nombre ?? 'quien lo pidió'}.</p>,
      textoConfirmar: 'Reabrir el mes',
      onConfirmar: () => correr(m, () => responderPedidoReabrir(m.pedido_id!, true, ''), `${mayuscula(nombre)} reabierto`),
    })
  }

  function cancelarPedido(m: MesFila) {
    confirmar({
      titulo: 'Cancelar el pedido',
      mensaje: <p>Se cancela el pedido para reabrir {nombrePeriodo(m.periodo)}. El mes sigue cerrado.</p>,
      textoConfirmar: 'Cancelar el pedido',
      textoCancelar: 'Volver',
      onConfirmar: () => correr(m, () => cancelarPedidoReabrir(m.pedido_id!), 'Pedido cancelado'),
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
        Los números de un mes que ya se pasó al contador no cambian solos. Si hace falta corregir algo, se pide que lo reabran con un motivo:
        lo decide quien tiene «Reabrir meses» y queda en el historial.
        {puedeCerrar && <> Lo que trae Fudo de un mes cerrado queda <b className="text-text">en espera</b> y se elige a qué mes va desde{' '}
          <Link href="/admin/gastos?estado=espera" className="font-semibold text-text underline decoration-2 underline-offset-4">Gastos › En espera</Link>.</>}
      </p>

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}
      {!puedeCerrar && !puedeReabrir && !errorCarga && (
        <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">
          Podés ver qué meses están cerrados. Para cerrar hace falta «Cerrar meses»; para reabrir, «Reabrir meses».
        </p>
      )}
      {puedeCerrar && !puedeReabrir && <AvisosPedidos meses={meses} actual={actual} />}
      {puedeReabrir && pedidos.length > 0 && (
        <p role="status" className="flex items-center gap-2 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-semibold text-warning">
          <IconMessageQuestion size={18} className="shrink-0" aria-hidden />
          {pedidos.length === 1 ? '1 pedido para reabrir un mes' : `${pedidos.length} pedidos para reabrir un mes`}
        </p>
      )}

      <ul className="divide-y divide-border overflow-hidden rounded-2xl border border-border bg-surface">
        {lista.map(m => {
          const cerrado = m.estado === 'cerrado'
          const p = pendientes(m)
          const pendiente = m.pedido_estado === 'pendiente' && !!m.pedido_id
          const rechazado = m.pedido_estado === 'rechazado' && cerrado
          return (
            <li key={m.periodo} id={`mes-${m.periodo}`} className="flex scroll-mt-24 flex-col gap-3 px-4 py-4 sm:flex-row sm:items-start sm:justify-between">
              <div className="min-w-0 space-y-1">
                <p className="flex flex-wrap items-center gap-2 font-semibold text-text">
                  {mayuscula(nombrePeriodo(m.periodo))}
                  <EstadoBadge dominio="periodos" estado={cerrado ? 'cerrado' : 'abierto'} />
                  {pendiente && <span className="rounded-full bg-warning-bg px-2 py-0.5 text-2xs font-bold uppercase text-warning">Pedido para reabrir</span>}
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
                {pendiente && (
                  <p className="text-sm text-text">
                    {m.pedido_mio ? 'Pediste' : `${m.pedido_por_nombre ?? 'Alguien'} pidió`} reabrirlo el {cuando(m.pedido_en)}: «{m.pedido_motivo}».
                    {m.pedido_mio && !puedeReabrir && <span className="text-muted"> Te avisamos cuando lo respondan.</span>}
                  </p>
                )}
                {rechazado && (
                  <p className="text-sm text-text">
                    {m.pedido_respondido_por_nombre ?? 'Alguien'} no lo reabrió el {cuando(m.pedido_respondido_en)}: «{m.pedido_respuesta}».
                  </p>
                )}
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
              <Acciones m={m} cerrado={cerrado} pendiente={pendiente} siguiente={siguiente} ocupado={ocupado}
                puedeCerrar={puedeCerrar} puedeReabrir={puedeReabrir}
                onCerrar={() => pedirCierre(m)} onMotivo={tipo => setMotivo({ tipo, mes: m })}
                onAceptar={() => aceptarPedido(m)} onCancelar={() => cancelarPedido(m)} />
            </li>
          )
        })}
      </ul>

      <ModalMotivo motivo={motivo} onClose={() => setMotivo(null)} />
    </div>
  )
}

/**
 * Para quien cierra y pide: lo que pasó con sus pedidos, arriba (el mes puede
 * quedar varias filas abajo). Reabiertos para volver a cerrar, los que no se
 * reabrieron con el motivo, y los que esperan respuesta.
 */
function AvisosPedidos({ meses, actual }: { meses: MesFila[]; actual: string }) {
  const reabiertos = meses.filter(m => m.estado !== 'cerrado' && m.reabierto_en && m.periodo < actual)
  const rechazados = meses.filter(m => m.estado === 'cerrado' && m.pedido_estado === 'rechazado' && m.pedido_mio)
  const esperando = meses.filter(m => m.pedido_estado === 'pendiente' && m.pedido_mio)
  if (reabiertos.length + rechazados.length + esperando.length === 0) return null
  const ver = (m: MesFila) => (
    <a href={`#mes-${m.periodo}`} className="presionable ml-auto inline-flex min-h-11 shrink-0 items-center font-semibold underline decoration-2 underline-offset-4">Ver</a>
  )
  return (
    <div className="space-y-2" role="status">
      {reabiertos.map(m => (
        <p key={`r${m.periodo}`} className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-xl border border-warning bg-warning-bg px-4 py-2 text-sm font-medium text-warning">
          <IconLockOpen size={16} className="shrink-0" aria-hidden />
          <span className="min-w-48 flex-1">{m.reabierto_por_nombre ?? 'Alguien'} reabrió {nombrePeriodo(m.periodo)}. Cuando termines de corregir, volvé a cerrarlo.</span>
          {ver(m)}
        </p>
      ))}
      {rechazados.map(m => (
        <p key={`n${m.periodo}`} className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-xl border border-border bg-surface px-4 py-2 text-sm text-text">
          <IconLock size={16} className="shrink-0 text-muted" aria-hidden />
          <span className="min-w-48 flex-1">{m.pedido_respondido_por_nombre ?? 'Alguien'} no reabrió {nombrePeriodo(m.periodo)}: «{m.pedido_respuesta}».</span>
          {ver(m)}
        </p>
      ))}
      {esperando.map(m => (
        <p key={`e${m.periodo}`} className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-xl border border-border bg-surface px-4 py-2 text-sm text-muted">
          <IconMessageQuestion size={16} className="shrink-0" aria-hidden />
          <span className="min-w-48 flex-1">Pediste reabrir {nombrePeriodo(m.periodo)}: esperando respuesta.</span>
          {ver(m)}
        </p>
      ))}
    </div>
  )
}

function Acciones({ m, cerrado, pendiente, siguiente, ocupado, puedeCerrar, puedeReabrir, onCerrar, onMotivo, onAceptar, onCancelar }: {
  m: MesFila
  cerrado: boolean
  pendiente: boolean
  siguiente: string | null
  ocupado: string | null
  puedeCerrar: boolean
  puedeReabrir: boolean
  onCerrar: () => void
  onMotivo: (tipo: Motivo['tipo']) => void
  onAceptar: () => void
  onCancelar: () => void
}) {
  const deshabilitado = ocupado != null
  let botones: ReactNode = null
  if (!cerrado) {
    if (puedeCerrar) {
      botones = (
        <button type="button" onClick={onCerrar} disabled={deshabilitado} className={m.periodo === siguiente ? botonPrim : botonSec}>
          <IconLock size={16} aria-hidden /> {ocupado === m.periodo ? 'Cerrando…' : 'Cerrar mes'}
        </button>
      )
    }
  } else if (puedeReabrir) {
    botones = pendiente ? (
      <>
        <button type="button" onClick={onAceptar} disabled={deshabilitado} className={botonPrim}>
          <IconLockOpen size={16} aria-hidden /> {ocupado === m.periodo ? 'Reabriendo…' : 'Reabrir'}
        </button>
        <button type="button" onClick={() => onMotivo('no_reabrir')} disabled={deshabilitado} className={botonSec}>No reabrir</button>
      </>
    ) : (
      <button type="button" onClick={() => onMotivo('reabrir')} disabled={deshabilitado} className={botonSec}>
        <IconLockOpen size={16} aria-hidden /> Reabrir
      </button>
    )
  } else if (puedeCerrar) {
    botones = pendiente
      ? (m.pedido_mio ? <button type="button" onClick={onCancelar} disabled={deshabilitado} className={botonSec}>Cancelar el pedido</button> : null)
      : (
        <button type="button" onClick={() => onMotivo('pedir')} disabled={deshabilitado} className={botonSec}>
          <IconMessageQuestion size={16} aria-hidden /> Pedir que lo reabran
        </button>
      )
  }
  if (!botones) return null
  return <div className="flex shrink-0 flex-col gap-2 sm:flex-row">{botones}</div>
}

const TEXTOS: Record<Motivo['tipo'], { titulo: (n: string) => string; texto: (n: string) => string; ayuda: string; boton: string; enviando: string; exito: (n: string) => string; falta: string }> = {
  reabrir: {
    titulo: n => `Reabrir ${n}`,
    texto: n => `Mientras esté abierto se pueden cargar y cambiar gastos, pagos y cobros de ${n}. Queda en el historial quién lo reabrió y por qué. Los cambios de Fudo que estaban esperando se aplican en la próxima actualización.`,
    ayuda: 'Por ejemplo: «llegó tarde la factura de la luz».',
    boton: 'Reabrir el mes', enviando: 'Reabriendo…', exito: n => `${mayuscula(n)} reabierto`,
    falta: 'Contá por qué se reabre el mes.',
  },
  pedir: {
    titulo: n => `Pedir que reabran ${n}`,
    texto: () => 'Le llega a quien tiene «Reabrir meses», que lo reabre o no. Te avisamos por la campanita cuando responda.',
    ayuda: 'Por ejemplo: «llegó tarde la factura de la luz».',
    boton: 'Pedir que lo reabran', enviando: 'Enviando…', exito: () => 'Pedido enviado',
    falta: 'Contá por qué hay que reabrir el mes.',
  },
  no_reabrir: {
    titulo: n => `No reabrir ${n}`,
    texto: () => 'El mes sigue cerrado. Le avisamos a quien lo pidió, con lo que escribas.',
    ayuda: 'Por ejemplo: «cargala en el mes siguiente».',
    boton: 'No reabrir', enviando: 'Enviando…', exito: () => 'Respuesta enviada',
    falta: 'Contá por qué no se reabre.',
  },
}

function ModalMotivo({ motivo, onClose }: { motivo: Motivo | null; onClose: () => void }) {
  return (
    <Modal open={!!motivo} onClose={onClose} title={motivo ? TEXTOS[motivo.tipo].titulo(nombrePeriodo(motivo.mes.periodo)) : ''}>
      {motivo && <CuerpoMotivo motivo={motivo} onClose={onClose} />}
    </Modal>
  )
}

function CuerpoMotivo({ motivo: { tipo, mes }, onClose }: { motivo: Motivo; onClose: () => void }) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const [texto, setTexto] = useState('')
  const [intento, setIntento] = useState(false)
  const nombre = nombrePeriodo(mes.periodo)
  const t = TEXTOS[tipo]

  function guardar() {
    setIntento(true)
    if (!texto.trim()) return
    startTransition(async () => {
      const r = tipo === 'reabrir' ? await reabrirMes(mes.periodo, texto)
        : tipo === 'pedir' ? await pedirReabrirMes(mes.periodo, texto)
        : await responderPedidoReabrir(mes.pedido_id!, false, texto)
      if (!r.ok) { toast.error(r.error); return }
      olvidarMesesCerrados()
      toast.success(t.exito(nombre))
      onClose()
    })
  }

  return (
    <div className="space-y-4">
      <p className="rounded-xl border border-border px-4 py-3 text-sm text-muted">{t.texto(nombre)}</p>
      <Field label="Motivo" obligatorio ayuda={t.ayuda}>
        <input className={`${controlClass} min-h-11 ${intento && !texto.trim() ? 'border-brand-red' : ''}`} value={texto}
          onChange={e => setTexto(e.target.value)} maxLength={300} aria-label="Motivo" autoFocus />
      </Field>
      {intento && !texto.trim() && <p role="alert" className="text-sm font-medium text-brand-red">{t.falta}</p>}
      <div className="flex gap-2">
        <button type="button" onClick={onClose} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2">
          Cancelar
        </button>
        <button type="button" onClick={guardar} disabled={pendiente}
          className="presionable min-h-11 flex-1 rounded-xl bg-accent text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
          {pendiente ? t.enviando : t.boton}
        </button>
      </div>
    </div>
  )
}
