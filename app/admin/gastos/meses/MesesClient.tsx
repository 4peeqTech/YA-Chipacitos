'use client'

import { useState, useTransition, type ReactNode } from 'react'
import Link from 'next/link'
import { IconAlertTriangle, IconLock, IconLockOpen, IconMessageQuestion } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import EstadoBadge from '@/components/ui/EstadoBadge'
import Modal from '@/components/ui/Modal'
import SelectorMes, { type EstadoMes } from '@/components/ui/SelectorMes'
import { Field, controlClass } from '@/components/ui/Field'
import { useConfirmar, useToast } from '@/components/ui/ProveedorUI'
import { formatearFecha, formatearFechaHora } from '@/lib/formato'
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

/** Una fila del historial general (periodos_historial). */
export interface EventoMes {
  en: string
  periodo: string
  evento: string
  quien: string | null
  motivo: string | null
  a_pedido_de: string | null
}

const EVENTOS: Record<string, { texto: string; punto: string }> = {
  cerro: { texto: 'Cerró el mes', punto: 'bg-text' },
  reabrio: { texto: 'Reabrió el mes', punto: 'bg-success' },
  pidio: { texto: 'Pidió que lo reabran', punto: 'bg-warning' },
  no_reabrio: { texto: 'No lo reabrió', punto: 'bg-brand-red' },
  cancelo: { texto: 'Canceló el pedido', punto: 'bg-faint' },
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

/** Un mes que no vino en la lista (más viejo que los últimos 12 y nunca cerrado): abierto, sin conteos. */
function mesSinDatos(periodo: string): MesFila {
  return {
    periodo, estado: 'abierto', cerrado_por_nombre: null, cerrado_en: null, reabierto_por_nombre: null, reabierto_en: null,
    motivo: null, en_espera: 0, cambios_fudo: 0, sin_cuenta: 0, gastos: -1, pedido_id: null, pedido_estado: null,
    pedido_motivo: null, pedido_por_nombre: null, pedido_en: null, pedido_mio: null, pedido_respuesta: null,
    pedido_respondido_por_nombre: null, pedido_respondido_en: null,
  }
}

/** Qué modal de motivo está abierto. */
type Motivo =
  | { tipo: 'reabrir'; mes: MesFila }
  | { tipo: 'pedir'; mes: MesFila }
  | { tipo: 'no_reabrir'; mes: MesFila }

export default function MesesClient({ meses, historial, errorCarga, errorHistorial, puedeCerrar, puedeReabrir, hoy, mesPedido }: {
  meses: MesFila[]
  historial: EventoMes[]
  errorCarga: string | null
  errorHistorial: string | null
  /** Admin con «Cerrar meses»: cierra y pide que reabran. */
  puedeCerrar: boolean
  /** «Reabrir meses» (el dueño): reabre y responde los pedidos. */
  puedeReabrir: boolean
  hoy: string
  /** El ?mes= de la dirección (un aviso o un link que lleva a un mes). */
  mesPedido: string | null
}) {
  const toast = useToast()
  const confirmar = useConfirmar()
  const [, startTransition] = useTransition()
  const [ocupado, setOcupado] = useState<string | null>(null)
  const [motivo, setMotivo] = useState<Motivo | null>(null)
  const actual = periodoDe(hoy)
  const siguiente = puedeCerrar ? mesQueSigue(meses, actual) : null
  const pedidos = meses.filter(m => m.pedido_estado === 'pendiente')
  const minimo = meses.reduce((min, m) => (m.periodo < min ? m.periodo : min), actual)
  const [elegido, setElegido] = useState(() => {
    if (mesPedido && mesPedido >= minimo && mesPedido <= actual) return mesPedido
    // A quien reabre, el primer pedido; a quien cierra, el mes que le toca cerrar.
    if (puedeReabrir && pedidos.length > 0) return pedidos[0].periodo
    return siguiente ?? actual
  })
  const [soloElegido, setSoloElegido] = useState(false)
  const mes = meses.find(m => m.periodo === elegido) ?? mesSinDatos(elegido)

  function elegir(m: string) {
    setElegido(m)
    // La dirección acompaña el mes elegido (para compartirla o volver), sin pedirle nada al servidor.
    window.history.replaceState(null, '', `?mes=${m}`)
  }

  const estados: Record<string, EstadoMes> = {}
  for (const m of meses) {
    if (m.pedido_estado === 'pendiente') estados[m.periodo] = { texto: 'pedido', aviso: true }
    else if (m.estado === 'cerrado') estados[m.periodo] = { texto: 'cerrado', icono: <IconLock size={10} aria-hidden /> }
    else if (m.periodo !== actual) estados[m.periodo] = { texto: 'abierto' }
  }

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

  const cerrado = mes.estado === 'cerrado'
  const p = pendientes(mes)
  const pendiente = mes.pedido_estado === 'pendiente' && !!mes.pedido_id
  const rechazado = mes.pedido_estado === 'rechazado' && cerrado
  const eventos = soloElegido ? historial.filter(e => e.periodo === elegido) : historial

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconLock}
        titulo="Cerrar mes"
        descripcion="Cuando un mes está cerrado, nadie carga ni cambia gastos, pagos ni cobros de ese mes."
        acciones={<AyudaLink seccion="admin" ancla="gastos-cerrar-mes" />}
      />

      {/* 22-12 (Nico): la regla es cerrar el mes anterior hasta el 10; es un aviso, no bloquea nada. */}
      <p className="max-w-3xl rounded-xl border border-border bg-surface2 px-4 py-3 text-sm text-text">
        <b>El mes anterior se cierra hasta el día 10.</b> Es la regla para pasarle los números al contador: el sistema no lo cierra solo.
      </p>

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
      {puedeCerrar && !puedeReabrir && <AvisosPedidos meses={meses} actual={actual} elegido={elegido} onVer={elegir} />}
      {puedeReabrir && pedidos.length > 0 && (
        <div role="status" className="max-w-3xl space-y-2">
          {pedidos.map(m => (
            <p key={m.periodo} className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-xl border border-warning bg-warning-bg px-4 py-2 text-sm font-semibold text-warning">
              <IconMessageQuestion size={18} className="shrink-0" aria-hidden />
              <span className="min-w-48 flex-1">{m.pedido_por_nombre ?? 'Alguien'} pidió reabrir {nombrePeriodo(m.periodo)}.</span>
              {m.periodo !== elegido && <BotonVer onClick={() => elegir(m.periodo)} />}
            </p>
          ))}
        </div>
      )}

      <div className="max-w-3xl space-y-4">
        <SelectorMes mes={elegido} min={minimo} max={actual} actual={actual} onElegir={elegir} estados={estados}
          etiqueta={<EstadoBadge dominio="periodos" estado={cerrado ? 'cerrado' : 'abierto'} />}
          leyenda={pedidos.length > 0 ? <span className="inline-flex items-center gap-1.5"><span className="size-1.5 rounded-full bg-warning" aria-hidden /> con pedido para reabrir</span> : 'Tocá un mes para ir directo.'} />

        <section aria-label={mayuscula(nombrePeriodo(mes.periodo))} className="space-y-4 rounded-2xl border border-border bg-surface p-4">
          <div className="flex flex-wrap items-center justify-between gap-2">
            <h2 className="font-syne text-lg font-bold text-text">{mayuscula(nombrePeriodo(mes.periodo))}</h2>
            <div className="flex flex-wrap items-center gap-2">
              {pendiente && <span className="rounded-full bg-warning-bg px-2 py-0.5 text-2xs font-bold uppercase text-warning">Pedido para reabrir</span>}
              {mes.periodo === actual && <span className="text-xs font-medium text-muted">mes actual</span>}
              <EstadoBadge dominio="periodos" estado={cerrado ? 'cerrado' : 'abierto'} />
            </div>
          </div>

          {!cerrado && mes.gastos >= 0 && (
            <dl className="grid grid-cols-2 gap-2 sm:grid-cols-4">
              <Dato titulo="Gastos del mes" valor={mes.gastos} />
              <Dato titulo="Sin cuenta" valor={mes.sin_cuenta} aviso />
              <Dato titulo="De Fudo en espera" valor={mes.en_espera} aviso />
              <Dato titulo="Cambios de Fudo" valor={mes.cambios_fudo} aviso />
            </dl>
          )}

          <div className="space-y-2 text-sm">
            {cerrado && <p className="text-text">Lo cerró {mes.cerrado_por_nombre ?? 'alguien'} el {cuando(mes.cerrado_en)}.</p>}
            {mes.reabierto_en && (
              <p className="text-muted">
                {cerrado ? 'Antes lo reabrió' : 'Lo reabrió'} {mes.reabierto_por_nombre ?? 'alguien'} el {cuando(mes.reabierto_en)}{mes.motivo ? <>: «{mes.motivo}»</> : null}.
              </p>
            )}
            {pendiente && (
              <p className="rounded-xl bg-surface2 px-3 py-2.5 text-text">
                {mes.pedido_mio ? 'Pediste' : `${mes.pedido_por_nombre ?? 'Alguien'} pidió`} reabrirlo el {cuando(mes.pedido_en)}: «{mes.pedido_motivo}».
                {mes.pedido_mio && !puedeReabrir && <span className="text-muted"> Te avisamos cuando lo respondan.</span>}
              </p>
            )}
            {rechazado && (
              <p className="rounded-xl bg-surface2 px-3 py-2.5 text-text">
                {mes.pedido_respondido_por_nombre ?? 'Alguien'} no lo reabrió el {cuando(mes.pedido_respondido_en)}: «{mes.pedido_respuesta}».
              </p>
            )}
            {p.length > 0 && (
              <p className="flex items-start gap-2 rounded-xl border border-warning bg-warning-bg px-3 py-2.5 font-medium text-warning">
                <IconAlertTriangle size={16} className="mt-0.5 shrink-0" aria-hidden />
                <span>{cerrado ? 'Pendiente' : 'Antes de cerrar conviene revisar'}: {p.join(' · ')}.{!cerrado && ' Podés cerrar igual.'}</span>
              </p>
            )}
            {!cerrado && puedeCerrar && (
              <p className="text-muted">Con el mes cerrado nadie carga, cambia, anula ni paga nada con fecha de {nombrePeriodo(mes.periodo)}. Para corregir algo después, hay que pedir que lo reabran.</p>
            )}
          </div>

          <Acciones m={mes} cerrado={cerrado} pendiente={pendiente} siguiente={siguiente} ocupado={ocupado}
            puedeCerrar={puedeCerrar} puedeReabrir={puedeReabrir}
            onCerrar={() => pedirCierre(mes)} onMotivo={tipo => setMotivo({ tipo, mes })}
            onAceptar={() => aceptarPedido(mes)} onCancelar={() => cancelarPedido(mes)} />
        </section>
      </div>

      <section aria-labelledby="historial-meses" className="space-y-3 rounded-2xl border border-border bg-surface p-4">
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div className="min-w-0">
            <h2 id="historial-meses" className="font-syne text-lg font-bold text-text">Historial</h2>
            <p className="text-sm text-muted">Cada vez que se cerró o se reabrió un mes, y los pedidos para reabrir.</p>
          </div>
          <div role="group" aria-label="Qué meses" className="flex flex-wrap gap-1.5">
            {[false, true].map(solo => (
              <button key={String(solo)} type="button" onClick={() => setSoloElegido(solo)} aria-pressed={soloElegido === solo}
                className={`presionable min-h-11 rounded-full border px-4 text-sm font-medium ${soloElegido === solo ? 'border-text bg-text text-bg' : 'border-border text-muted hover:text-text'}`}>
                {solo ? `Solo ${nombrePeriodo(elegido)}` : 'Todos los meses'}
              </button>
            ))}
          </div>
        </div>

        {errorHistorial && <p role="alert" className="text-sm text-brand-red">{errorHistorial}</p>}
        {!errorHistorial && eventos.length === 0 && (
          <p className="py-4 text-sm text-muted">{soloElegido ? `Nada todavía en ${nombrePeriodo(elegido)}.` : 'Todavía no se cerró ningún mes.'}</p>
        )}
        {eventos.length > 0 && (
          <>
            {/* Celular: lista. */}
            <ul className="divide-y divide-border sm:hidden">
              {eventos.map((e, i) => (
                <li key={i} className="space-y-0.5 py-2.5 text-sm">
                  <p className="font-semibold text-text"><QuePaso e={e} />{!soloElegido && <span className="font-normal text-muted"> · {mayuscula(nombrePeriodo(e.periodo))}</span>}</p>
                  <p className="text-xs text-muted">{e.quien ?? 'Alguien'} · <span suppressHydrationWarning>{formatearFechaHora(e.en)}</span></p>
                  {e.motivo && <p className="text-text">{e.motivo}{e.a_pedido_de && <span className="text-muted"> · lo pidió {e.a_pedido_de}</span>}</p>}
                </li>
              ))}
            </ul>
            {/* Escritorio: tabla. */}
            <div className="hidden overflow-x-auto sm:block">
              <table className="w-full text-sm">
                <thead>
                  <tr className="border-b border-border text-left text-xs text-muted">
                    <th className="px-2.5 py-2 font-semibold">Cuándo</th>
                    {!soloElegido && <th className="px-2.5 py-2 font-semibold">Mes</th>}
                    <th className="px-2.5 py-2 font-semibold">Qué pasó</th>
                    <th className="px-2.5 py-2 font-semibold">Quién</th>
                    <th className="px-2.5 py-2 font-semibold">Motivo</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-border">
                  {eventos.map((e, i) => (
                    <tr key={i} className="align-top">
                      <td className="whitespace-nowrap px-2.5 py-2.5 text-muted" suppressHydrationWarning>{formatearFechaHora(e.en)}</td>
                      {!soloElegido && (
                        <td className="whitespace-nowrap px-2.5 py-2.5">
                          <button type="button" onClick={() => elegir(e.periodo)} className="presionable -my-2.5 inline-flex min-h-11 items-center text-text underline decoration-border decoration-2 underline-offset-4 hover:decoration-accent">
                            {mayuscula(nombrePeriodo(e.periodo))}
                          </button>
                        </td>
                      )}
                      <td className="whitespace-nowrap px-2.5 py-2.5 font-semibold text-text"><QuePaso e={e} /></td>
                      <td className="px-2.5 py-2.5 text-text">{e.quien ?? 'Alguien'}</td>
                      <td className="px-2.5 py-2.5 text-text">
                        {e.motivo ?? <span className="text-faint">—</span>}
                        {e.a_pedido_de && <span className="text-muted"> · lo pidió {e.a_pedido_de}</span>}
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </>
        )}
      </section>

      <ModalMotivo motivo={motivo} onClose={() => setMotivo(null)} />
    </div>
  )
}

function QuePaso({ e }: { e: EventoMes }) {
  const ev = EVENTOS[e.evento] ?? { texto: e.evento, punto: 'bg-faint' }
  return <span className="inline-flex items-center gap-2"><span className={`size-2 shrink-0 rounded-full ${ev.punto}`} aria-hidden />{ev.texto}</span>
}

function Dato({ titulo, valor, aviso = false }: { titulo: string; valor: number; aviso?: boolean }) {
  return (
    <div className="rounded-xl bg-surface2 px-3 py-2.5">
      <dt className="text-xs text-muted">{titulo}</dt>
      <dd className={`text-base font-semibold ${aviso && valor > 0 ? 'text-warning' : 'text-text'}`}>{valor}</dd>
    </div>
  )
}

function BotonVer({ onClick }: { onClick: () => void }) {
  return (
    <button type="button" onClick={onClick} className="presionable ml-auto inline-flex min-h-11 shrink-0 items-center font-semibold underline decoration-2 underline-offset-4">Ver</button>
  )
}

/**
 * Para quien cierra y pide: lo que pasó con sus pedidos, arriba (el mes puede
 * quedar varias filas abajo). Reabiertos para volver a cerrar, los que no se
 * reabrieron con el motivo, y los que esperan respuesta.
 */
function AvisosPedidos({ meses, actual, elegido, onVer }: { meses: MesFila[]; actual: string; elegido: string; onVer: (periodo: string) => void }) {
  const reabiertos = meses.filter(m => m.estado !== 'cerrado' && m.reabierto_en && m.periodo < actual)
  const rechazados = meses.filter(m => m.estado === 'cerrado' && m.pedido_estado === 'rechazado' && m.pedido_mio)
  const esperando = meses.filter(m => m.pedido_estado === 'pendiente' && m.pedido_mio)
  if (reabiertos.length + rechazados.length + esperando.length === 0) return null
  // «Ver» lleva al mes; si ya es el elegido, no hace falta.
  const ver = (m: MesFila) => (m.periodo === elegido ? null : <BotonVer onClick={() => onVer(m.periodo)} />)
  return (
    <div className="max-w-3xl space-y-2" role="status">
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
