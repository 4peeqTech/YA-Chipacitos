'use client'

import AvisoMesCerrado from './AvisoMesCerrado'
import EsperaFudo from './EsperaFudo'
import { useCallback, useEffect, useMemo, useRef, useState, useTransition } from 'react'
import {
  IconAlertTriangle, IconBuildingStore, IconCircleCheck, IconCircleX, IconDeviceFloppy, IconFileText, IconLock,
  IconPaperclip, IconReceipt, IconRepeat, IconTrash, IconWallet, IconX,
} from '@tabler/icons-react'
import { unstable_rethrow } from 'next/navigation'
import Link from 'next/link'
import LinkEntidad from '@/components/ui/LinkEntidad'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { ChipGroup } from '@/components/ui/Chip'
import { Puntos } from '@/components/ui/Cargando'
import { Field, controlClass } from '@/components/ui/Field'
import { useConfirmar, useToast } from '@/components/ui/ProveedorUI'
import { AvisoSinConfirmar, useSinConfirmar } from '@/components/ui/SinConfirmar'
import { useRevisarPantalla } from '@/components/ui/useRevisarPantalla'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { puede } from '@/lib/permisos/acceso'
import { ACCIONES } from '@/lib/permisos/catalogo'
import { formatearFecha, formatearFechaHora, formatearMonedaExacta } from '@/lib/formato'
import { nombreMesCorto } from '@/lib/gastos/tarjeta'
import { hoyISO, hoyISOArgentina } from '@/lib/fechas'
import { mensajeError } from '@/lib/errores'
import type { CuentaPlan } from '@/lib/gastos/plan'
import {
  armarPagos, bloqueoFactura, formInicial, hayCambios, motivoNoAnular, tienePagos, validarGasto,
  type AdjuntoFila, type CampoGasto, type FormGasto, type GastoVista, type PagoVista, type ProveedorGasto,
} from '@/lib/gastos/modelo'
import { soloClasifica } from '@/lib/gastos/clasificar'
import { TIPOS_COMPROBANTE, ajustarAlMonto, conDesglose, repartoParaGuardar, vencimientosSegunComprobante } from '@/lib/gastos/carga'
import {
  agregarAdjuntoGasto, anularGasto, anularPagoGasto, confirmarCuentaGasto, detalleGasto, gastosDelPago, guardarGasto, posiblesDuplicados, quitarAdjuntoGasto,
  type GastoDelPago, type PosibleDuplicado, type VencimientoSaldo,
} from './acciones'
import { CampoPeriodo, CampoProveedor, SeccionComprobante, SeccionReparto, SeccionVencimientos } from './CamposCarga'
import EstadoGasto from './EstadoGasto'
import { MAX_MB_ARCHIVO, TIPOS_ARCHIVO, abrirArchivoGasto, borrarArchivoGasto, subirArchivoGasto } from './archivos'
import RegistrarPago from './RegistrarPago'
import { cuentasParaForma, opcionesForma } from '@/lib/gastos/formas'
import { comprobanteCorto, faltaReflejar, type CuentaPago, type FormaPago, type TotalesPago } from '@/lib/gastos/pagos'
import CampoCuenta from './CampoCuenta'
import HistorialCambios from '@/components/ui/HistorialCambios'

const botonPrimario = 'presionable min-h-11 inline-flex items-center justify-center gap-2 rounded-xl bg-accent px-5 text-sm font-semibold text-black hover:opacity-90 disabled:opacity-50'
const botonSecundario = 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50'
const botonTexto = 'presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl px-3 text-sm font-medium text-text hover:bg-surface2 disabled:opacity-50'

/** Abre un archivo del bucket privado con un link firmado. */
function BotonArchivo({ valor, texto }: { valor: string; texto: string }) {
  const toast = useToast()
  const [abriendo, setAbriendo] = useState(false)
  async function abrir() {
    setAbriendo(true)
    const ok = await abrirArchivoGasto(valor)
    setAbriendo(false)
    if (!ok) toast.error('No pudimos abrir el archivo. Puede que se haya borrado: probá de nuevo o subilo otra vez.')
  }
  return (
    <button type="button" onClick={abrir} disabled={abriendo} className={botonTexto}>
      {abriendo ? <Puntos /> : <IconFileText size={15} aria-hidden />}
      <span className="truncate underline decoration-accent decoration-2 underline-offset-4">{texto}</span>
    </button>
  )
}

/** Un pago del historial. Anular pide el motivo acá mismo. */
/** G8: «Pagado con <tarjeta> en N cuotas», con qué cuota pagó cada resumen. */
function CuotasPago({ cuotas, caja }: { cuotas: NonNullable<PagoVista['cuotas']>; caja: string | null }) {
  const pagas = cuotas.filter(c => c.pagada).length
  return (
    <details className="text-xs text-muted">
      <summary className="presionable inline-flex min-h-11 cursor-pointer items-center">
        Pagado con {caja ?? 'la tarjeta'} en {cuotas.length === 1 ? '1 pago' : `${cuotas.length} cuotas`} · {pagas} de {cuotas.length} {pagas === 1 ? 'paga' : 'pagas'} en resúmenes
      </summary>
      <ul className="space-y-0.5 pb-1">
        {cuotas.map(c => (
          <li key={c.nro} className="flex flex-wrap gap-x-2">
            <span className="tabular-nums">Cuota {c.nro} · {nombreMesCorto(c.mes)} · {formatearMonedaExacta(c.importe)}</span>
            <span className={c.pagada ? 'text-success' : ''}>{c.pagada ? `paga${c.pagadaEl ? ` el ${formatearFecha(c.pagadaEl)}` : ''}` : 'pendiente'}</span>
          </li>
        ))}
      </ul>
    </details>
  )
}

/** 28-12: el resto de lo que canceló un pago de varios gastos. Se trae al abrirlo. */
function GastosDelPago({ pago, gastoId }: { pago: PagoVista; gastoId: string }) {
  const [abierto, setAbierto] = useState(false)
  const [gastos, setGastos] = useState<GastoDelPago[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  async function alternar() {
    setAbierto(!abierto)
    if (abierto || gastos) return
    setError(null)
    const r = await gastosDelPago(pago.id)
    if (r.ok) setGastos(r.data)
    else setError(r.error)
  }
  return (
    <div className="text-xs text-muted">
      <p>Parte de un pago de {formatearMonedaExacta(pago.importePago)} que cubre {pago.gastosDelPago} comprobantes</p>
      <button type="button" onClick={() => void alternar()} aria-expanded={abierto}
        className="presionable min-h-11 font-semibold text-text underline underline-offset-4">
        {abierto ? 'Ocultar qué canceló ese pago' : 'Ver qué canceló ese pago'}
      </button>
      {abierto && (error ? <p role="alert" className="text-brand-red">{error}</p>
        : !gastos ? <p className="flex min-h-11 items-center"><Puntos /></p>
        : (
          <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border">
            {gastos.map(g => (
              <li key={g.gastoId} className="flex items-start justify-between gap-3 px-3 py-2">
                <div className="min-w-0">
                  <p className="line-clamp-2 break-words text-sm font-medium text-text">{g.nombre}</p>
                  <p>{[g.detalle, g.gastoId === gastoId && 'este gasto'].filter(Boolean).join(' · ')}</p>
                </div>
                <p className={`shrink-0 text-sm font-semibold tabular-nums ${g.monto < 0 ? 'text-success' : 'text-text'}`}>
                  {g.monto < 0 ? '−' : ''}{formatearMonedaExacta(Math.abs(g.monto))}
                </p>
              </li>
            ))}
          </ul>
        ))}
    </div>
  )
}

function FilaPago({ pago, gastoId, ocupado, puedeAnular, onAnular }: { pago: PagoVista; gastoId: string; ocupado: boolean; puedeAnular: boolean; onAnular: (motivo: string) => void }) {
  const [anulando, setAnulando] = useState(false)
  const [motivo, setMotivo] = useState('')
  const anulado = pago.anulado
  // 22-12: el pago de una liquidación se anula con la liquidación entera (deshace también las transferencias).
  const deLiquidacion = pago.formaPago === 'Liquidación'
  return (
    <li className={`space-y-2 px-4 py-3 ${anulado ? 'opacity-60' : ''}`}>
      <div className="flex flex-wrap items-start justify-between gap-x-3 gap-y-1">
        <div className="min-w-0 text-sm">
          <p className="font-medium text-text">
            <span className={`tabular-nums ${anulado ? 'line-through' : ''}`}>{formatearMonedaExacta(pago.monto)}</span>
            <span className="text-muted"> · {pago.fecha ? formatearFecha(pago.fecha) : 'sin fecha'}</span>
          </p>
          <p className="text-xs text-muted">
            {[pago.formaPago, pago.caja && `desde ${pago.caja}`, pago.origen === 'fudo' ? 'desde Fudo' : pago.registradoPor && `por ${pago.registradoPor}`].filter(Boolean).join(' · ')}
          </p>
          {pago.gastosDelPago > 1 && (
            <GastosDelPago pago={pago} gastoId={gastoId} />
          )}
          {pago.rechazo && (
            <p className="text-xs text-brand-red">
              Rechazaron el cheque N° {pago.rechazo.numero}{pago.rechazo.motivo ? ` (${pago.rechazo.motivo})` : ''}: vuelve a deberse este importe.
            </p>
          )}
          {pago.monto < 0 && !pago.rechazo && <p className="text-xs text-success">Nota de crédito aplicada en un pago</p>}
          {pago.cheques && !pago.rechazo && <p className="text-xs text-muted">Con {pago.cheques}</p>}
          {pago.cuotas && pago.cuotas.length > 0 && !pago.rechazo && <CuotasPago cuotas={pago.cuotas} caja={pago.caja} />}
          {pago.nota && <p className="text-xs text-muted">{pago.nota}</p>}
          {deLiquidacion && !anulado && (
            <p className="text-xs text-muted">Para anularlo, anulá la liquidación en Tesorería › Liquidación.</p>
          )}
          {anulado && (
            <p className="text-xs text-muted">
              Anulado {formatearFechaHora(anulado.en)}{anulado.por && <> por {anulado.por}</>}{anulado.motivo && <>: {anulado.motivo}</>}
            </p>
          )}
        </div>
        <div className="flex flex-wrap items-center gap-1">
          {pago.comprobanteUrl && <BotonArchivo valor={pago.comprobanteUrl} texto="Comprobante" />}
          {deLiquidacion && !anulado && (
            <Link href="/admin/tesoreria/liquidacion" className={botonTexto}>Ver la liquidación</Link>
          )}
          {puedeAnular && !anulado && pago.origen === 'app' && !pago.rechazo && !anulando && !deLiquidacion && (
            <button type="button" onClick={() => setAnulando(true)} disabled={ocupado} className={botonTexto}>
              <IconCircleX size={15} className="text-brand-red" aria-hidden /> Anular
            </button>
          )}
        </div>
      </div>
      {/* Al anularse, el pago se queda en la lista: el panel se cierra solo. */}
      {anulando && !anulado && (
        <div className="space-y-2 rounded-xl border border-border bg-surface px-3 py-3">
          <p className="text-sm text-text">
            {pago.gastosDelPago > 1
              ? `El pago entero (${formatearMonedaExacta(pago.importePago)}) deja de sumar y sus ${pago.gastosDelPago} gastos vuelven a quedar pendientes. Queda en el historial.`
              : 'El pago deja de sumar y el gasto vuelve a quedar pendiente por ese monto. Queda en el historial.'}
            {pago.cheques && ' Sus cheques propios quedan anulados y los de terceros vuelven a la cartera.'}
          </p>
          <input
            aria-label="Motivo de la anulación"
            value={motivo}
            onChange={e => setMotivo(e.target.value)}
            maxLength={300}
            placeholder="Motivo: por ejemplo, se cargó dos veces"
            className={`${controlClass} min-h-11`}
          />
          <div className="flex flex-wrap justify-end gap-2">
            <button type="button" onClick={() => { setAnulando(false); setMotivo('') }} disabled={ocupado} className={botonSecundario}>Cancelar</button>
            <button
              type="button"
              onClick={() => onAnular(motivo)}
              disabled={ocupado || !motivo.trim()}
              className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-brand-red px-4 text-sm font-semibold text-white hover:opacity-90 disabled:opacity-50"
            >
              {ocupado ? <Puntos /> : <IconCircleX size={15} aria-hidden />} Anular pago
            </button>
          </div>
        </div>
      )}
    </li>
  )
}

/** El primer vencimiento con saldo (para ordenar y mostrar el pago). */
function proximoVencimiento(vs: VencimientoSaldo[] | undefined): string | null {
  return vs?.find(v => v.saldo > 0)?.fecha ?? null
}

/** Estado del pago, botón para registrar y el historial. */
function SeccionPagos({
  gasto, pagos, vencimientos, cargando, ocupado, actualizando, demora, onActualizar, conCambios, onPagar, puedeAnular, onAnular,
}: {
  gasto: GastoVista
  pagos: PagoVista[] | null
  /** Lo pagado repartido entre los vencimientos, del más viejo al más nuevo. */
  vencimientos: VencimientoSaldo[] | null
  cargando: boolean
  ocupado: boolean
  /** Se registró un pago (o quedó sin confirmar) y el gasto todavía no llegó actualizado: lo que se ve es viejo. */
  actualizando: boolean
  /** Tarda más de lo normal: se ofrece actualizar a mano. */
  demora: boolean
  onActualizar: () => void
  /** Hay cambios sin guardar: pagar los mezclaría con un monto viejo. */
  conCambios: boolean
  /** Sin «Pagar gastos» no se ofrece registrar un pago. */
  onPagar?: () => void
  /** Anular un pago: «Pagar gastos» o «Anular gastos y pagos» (como pagos_anular en la base). */
  puedeAnular: boolean
  onAnular: (pagoId: string, motivo: string) => void
}) {
  // Una nota de crédito no se paga: queda a favor y se descuenta al pagarle una factura (G5).
  const esNC = gasto.signo < 0
  // 20-12: un comprobante solo para el crédito fiscal tampoco se paga.
  const soloIva = gasto.usoGastos === 'solo_iva'
  const sePuedePagar = gasto.saldo > 0 && gasto.estado !== 'Anulado' && !esNC && !soloIva
  // En cuotas, la fecha que importa es la de la primera sin pagar: la del gasto es siempre la de la cuota 1.
  const proxima = proximoVencimiento(vencimientos ?? undefined)
  const vence = proxima ?? gasto.fechaVencimiento
  const vencido = gasto.vencido && (!proxima || proxima < hoyISOArgentina())
  // G9: uno de Fudo en espera no se paga hasta elegir el mes (la base también lo rechaza).
  const enEspera = gasto.espera?.tipo === 'gasto'
  return (
    <section className="overflow-hidden rounded-xl border border-border bg-surface2" aria-label="Pagos del gasto">
      <div className="flex flex-wrap items-center justify-between gap-3 px-4 py-3">
        <div className="min-w-0 space-y-1 text-sm">
          {actualizando ? <p role="status" className="flex items-center gap-2 font-semibold text-text"><Puntos /> Actualizando</p> : <EstadoGasto g={gasto} />}
          {actualizando ? (
            <p className="text-muted">{demora ? 'Está tardando más de lo normal. No registres el pago de nuevo.' : 'Estamos trayendo los pagos de este gasto.'}</p>
          ) : <p className="text-muted">
            {gasto.estado === 'Anulado'
              ? (gasto.fudo ? 'Se anuló en Fudo: no suma en ningún total.' : 'Anulado: no suma en ningún total.')
              : soloIva
                ? 'Solo para el crédito fiscal: suma en la posición de IVA, pero no es gasto y no se paga.'
              : esNC
                ? <>Nota de crédito: <span className="font-semibold tabular-nums text-success">{formatearMonedaExacta(gasto.saldo)}</span> a favor con el proveedor. No se paga: se descuenta al pagarle una factura desde la Agenda de pagos.</>
              : gasto.estado === 'Pagado'
                ? <>Pagado entero: <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(gasto.monto)}</span></>
                : gasto.pagado > 0
                  ? <>Pagado <span className="tabular-nums">{formatearMonedaExacta(gasto.pagado)}</span> de <span className="tabular-nums">{formatearMonedaExacta(gasto.monto)}</span> · falta <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(gasto.saldo)}</span></>
                  : <>Falta pagar <span className="font-semibold tabular-nums text-text">{formatearMonedaExacta(gasto.saldo)}</span></>}
            {vence && sePuedePagar && (
              <span className={vencido ? 'font-semibold text-warning' : ''}>
                {' · '}{vencido ? 'venció' : 'vence'} el {formatearFecha(vence)}
              </span>
            )}
          </p>}
          {onPagar && sePuedePagar && !enEspera && !actualizando && conCambios && <p className="text-xs text-muted">Guardá los cambios antes de registrar un pago.</p>}
          {onPagar && sePuedePagar && enEspera && <p className="text-xs text-muted">Elegí el mes arriba para poder pagarlo.</p>}
        </div>
        {actualizando && demora && <button type="button" onClick={onActualizar} className={botonSecundario}>Actualizar</button>}
        {onPagar && sePuedePagar && !enEspera && !actualizando && (
          <button type="button" onClick={onPagar} disabled={ocupado || conCambios} className={botonPrimario}>
            <IconWallet size={16} aria-hidden /> Registrar pago
          </button>
        )}
      </div>
      {!esNC && gasto.estado !== 'Anulado' && vencimientos && vencimientos.length > 1 && (
        <ul className="divide-y divide-border border-t border-border bg-surface text-sm" aria-label="Vencimientos">
          {vencimientos.map(v => (
            <li key={v.nro} className="flex flex-wrap items-center justify-between gap-x-3 gap-y-1 px-4 py-2">
              <span className="text-text">Cuota {v.nro} · vence el {formatearFecha(v.fecha)}</span>
              <span className="tabular-nums">
                <span className="text-text">{formatearMonedaExacta(v.importe)}</span>
                <span className={`ml-2 text-xs ${v.saldo <= 0 ? 'text-success' : v.pagado > 0 ? 'text-warning' : 'text-muted'}`}>
                  {v.saldo <= 0 ? 'pagada' : v.pagado > 0 ? `faltan ${formatearMonedaExacta(v.saldo)}` : 'sin pagar'}
                </span>
              </span>
            </li>
          ))}
        </ul>
      )}
      {cargando && !pagos ? (
        <p className="flex items-center gap-2 border-t border-border px-4 py-3 text-sm text-muted"><Puntos /> Trayendo los pagos</p>
      ) : pagos && pagos.length > 0 && (
        <ul className="divide-y divide-border border-t border-border bg-surface" aria-label="Historial de pagos">
          {pagos.map(p => <FilaPago key={p.clave} pago={p} gastoId={gasto.id} ocupado={ocupado} puedeAnular={puedeAnular} onAnular={motivo => onAnular(p.id, motivo)} />)}
        </ul>
      )}
    </section>
  )
}

/** La factura o el ticket del gasto. En un gasto nuevo se suben al guardar. */
function SeccionAdjuntos({
  adjuntos, enEspera, ocupado, onElegir, onQuitar, onQuitarEnEspera,
}: {
  adjuntos: AdjuntoFila[]
  enEspera: File[]
  ocupado: boolean
  onElegir: (archivos: File[]) => void
  onQuitar: (a: AdjuntoFila) => void
  onQuitarEnEspera: (i: number) => void
}) {
  const input = useRef<HTMLInputElement>(null)
  return (
    <Field label="Factura o ticket" ayuda={`Opcional. Fotos o PDF de hasta ${MAX_MB_ARCHIVO} MB.`}>
      <div className="space-y-2">
        {(adjuntos.length > 0 || enEspera.length > 0) && (
          <ul className="divide-y divide-border rounded-xl border border-border">
            {adjuntos.map(a => (
              <li key={a.id} className="flex min-h-11 items-center gap-2 px-2">
                <span className="min-w-0 flex-1"><BotonArchivo valor={a.ruta} texto={a.nombre} /></span>
                <button type="button" onClick={() => onQuitar(a)} disabled={ocupado} aria-label={`Quitar ${a.nombre}`}
                  className="presionable flex size-11 shrink-0 items-center justify-center rounded-xl text-muted hover:bg-surface2 hover:text-brand-red disabled:opacity-50">
                  <IconTrash size={16} aria-hidden />
                </button>
              </li>
            ))}
            {enEspera.map((f, i) => (
              <li key={`${f.name}-${i}`} className="flex min-h-11 items-center gap-3 px-3">
                <IconFileText size={16} className="shrink-0 text-accent-fg" aria-hidden />
                <span className="min-w-0 flex-1 truncate text-sm text-text">{f.name}</span>
                <span className="text-xs text-muted">se sube al guardar</span>
                <button type="button" onClick={() => onQuitarEnEspera(i)} disabled={ocupado} aria-label={`Quitar ${f.name}`}
                  className="presionable flex size-11 shrink-0 items-center justify-center rounded-xl text-muted hover:bg-surface2 hover:text-brand-red disabled:opacity-50">
                  <IconX size={16} aria-hidden />
                </button>
              </li>
            ))}
          </ul>
        )}
        <label className="presionable flex min-h-11 cursor-pointer items-center gap-3 rounded-xl border border-dashed border-border px-4 py-3 text-sm text-muted transition-colors hover:border-accent hover:text-text focus-within:border-accent">
          {ocupado ? <Puntos /> : <IconPaperclip size={17} className="shrink-0" aria-hidden />}
          Adjuntar la factura, el ticket o una foto
          <input
            ref={input}
            type="file"
            multiple
            accept={TIPOS_ARCHIVO}
            disabled={ocupado}
            className="sr-only"
            onChange={e => { onElegir([...(e.target.files ?? [])]); if (input.current) input.current.value = '' }}
          />
        </label>
      </div>
    </Field>
  )
}

// T5 (cierre de Gastos): el historial del gasto muestra solo lo que cambia la plata o la clasificación.
const CAMPOS_HISTORIAL = ['cuenta', 'monto', 'fecha', 'periodo', 'local', 'proveedor_id', 'estado', 'forma_pago',
  'comprobante_tipo', 'comprobante_numero', 'fecha_vencimiento']
const ETIQUETAS_HISTORIAL: Record<string, string> = {
  cuenta: 'Cuenta', monto: 'Monto', fecha: 'Fecha', periodo: 'Período', local: 'Local', proveedor_id: 'Proveedor',
  estado: 'Estado', forma_pago: 'Forma de pago', comprobante_tipo: 'Comprobante', comprobante_numero: 'Número',
  fecha_vencimiento: 'Vence',
}
const COMPROBANTE_HISTORIAL: Record<string, string> = Object.fromEntries(TIPOS_COMPROBANTE.map(t => [t.valor, t.label]))

export default function GastoForm({
  gasto,
  proveedores,
  formasPago,
  pagoCatalogos,
  onPagando,
  hoy,
  locales,
  cuentas,
  onCambios,
  onListo,
  onCancelar,
}: {
  /** null = gasto nuevo. */
  gasto: GastoVista | null
  /** Las cuentas del plan que se eligen en Gastos. */
  cuentas: CuentaPlan[]
  /** Todos, con su estado: el form ofrece los activos y muestra el archivado actual. */
  proveedores: ProveedorGasto[]
  formasPago: string[]
  /** G5: para Registrar pago y «Ya está pagado». */
  pagoCatalogos: { cuentas: CuentaPago[]; formas: FormaPago[] }
  /** Mientras se paga: el gasto como estaba, para que la ficha no se cierre si sale de la lista. */
  onPagando?: (gasto: GastoVista | null) => void
  hoy: string
  /** Activos (locales_config); el del gasto se muestra aunque esté inactivo. */
  locales: string[]
  onCambios: (hay: boolean) => void
  onListo: () => void
  onCancelar: () => void
}) {
  const confirmar = useConfirmar()
  const toast = useToast()
  const [isPending, startTransition] = useTransition()
  // Quien ve Gastos sin «Cargar y editar gastos» abre el gasto en solo lectura (QA 16-12).
  // Pagar y anular tienen su propia acción, como en la base.
  const acceso = useAcceso()
  const esAdmin = acceso?.esAdmin === true
  const soloLectura = !esAdmin && !puede(acceso, ACCIONES.cargarGastos)
  const puedePagar = esAdmin || puede(acceso, ACCIONES.pagarGastos)
  const puedeAnularGasto = esAdmin || puede(acceso, ACCIONES.anularGastos)
  // Los mismos que deja la base (historial_cambios_lectura): a otro le devuelve vacío y parecería que no hubo cambios.
  const veHistorial = puedePagar || puede(acceso, ACCIONES.verTesoreria) || puede(acceso, ACCIONES.gestionarTesoreria)
  const inicial = useMemo(
    () => formInicial(gasto, hoyISO(), { local: 'YA! FABRICA', formaPago: formasPago.includes('Transferencia') ? 'Transferencia' : formasPago[0] }),
    [gasto, formasPago],
  )
  const [form, setForm] = useState<FormGasto>(inicial)
  const [intento, setIntento] = useState(false)
  const [pagando, setPagando] = useState(false)
  // 28-12: recién pagado, el gasto tarda en llegar actualizado; mientras, no se muestra lo viejo ni se ofrece pagar otra vez.
  const [antesDelPago, setAntesDelPago] = useState<TotalesPago | null>(null)
  const [revisando, revisar] = useRevisarPantalla()
  const esperaPago = !!gasto && faltaReflejar(antesDelPago, gasto)
  // Llegó actualizado: se olvida lo de antes (si se anula ese pago, los totales vuelven a ser los mismos).
  if (antesDelPago && !esperaPago) setAntesDelPago(null)
  const actualizando = revisando || esperaPago
  const [demora, setDemora] = useState(false)
  useEffect(() => {
    if (!actualizando) return
    const t = setTimeout(() => setDemora(true), 30_000)
    return () => { clearTimeout(t); setDemora(false) }
  }, [actualizando])
  const [subiendo, setSubiendo] = useState(false)
  const [detalle, setDetalle] = useState<{ pagos: PagoVista[]; adjuntos: AdjuntoFila[]; vencimientos: VencimientoSaldo[] } | null>(null)
  const [cargandoDetalle, setCargandoDetalle] = useState(false)
  const [errorDetalle, setErrorDetalle] = useState<string | null>(null)
  const [enEspera, setEnEspera] = useState<File[]>([])
  const [comprobanteAlta, setComprobanteAlta] = useState<File | null>(null)
  // G3: proveedores dados de alta desde acá, posible repetido y anulación con motivo.
  const [nuevos, setNuevos] = useState<ProveedorGasto[]>([])
  const listaProveedores = useMemo(() => [...proveedores, ...nuevos.filter(n => !proveedores.some(p => p.id === n.id))], [proveedores, nuevos])
  const [duplicados, setDuplicados] = useState<PosibleDuplicado[] | null>(null)
  const [anulando, setAnulando] = useState(false)
  const [motivoAnular, setMotivoAnular] = useState('')
  const ocupado = isPending || subiendo

  const esNuevo = gasto == null
  // 20-12: un comprobante solo para el crédito fiscal no se paga: sin vencimiento ni forma de pago a la vista.
  const esSoloIva = cuentas.find(c => c.codigo === form.cuenta)?.usoGastos === 'solo_iva'
  // G5: «Ya está pagado» ofrece solo las cuentas que van con la forma (la base lo valida igual).
  const tipoFormaPrevista = pagoCatalogos.formas.find(f => f.nombre === form.formaPago)?.tipo
  // Con cheques o tarjeta (cuotas) se paga desde Registrar pago, no como «Ya está pagado».
  const conCheque = tipoFormaPrevista === 'cheque_propio' || tipoFormaPrevista === 'echeq_propio' || tipoFormaPrevista === 'cheque_terceros'
    || tipoFormaPrevista === 'tarjeta'
  const cuentasYaPagado = tipoFormaPrevista && !conCheque ? cuentasParaForma(tipoFormaPrevista, pagoCatalogos.cuentas) : []
  const deFudo = gasto?.fudo != null
  const bloqueo = bloqueoFactura(gasto)
  // Un gasto de Fudo: monto, fecha, local y proveedor los manda Fudo.
  const candado = bloqueo != null || deFudo
  const conPagos = (gasto?.pagos ?? 0) > 0
  const conCambios = hayCambios(form, inicial)
  // Ponerle la cuenta por primera vez (Fudo, cargado por el local) no pide motivo: no cambia la plata.
  // Y sin cambios todavía no se muestra: aparece recién cuando se cambia algo que lo necesita.
  const pideMotivo = conPagos && conCambios && !soloClasifica(inicial, form)
  // Crédito fiscal: los vencimientos no se ven, así que no pueden trabar el guardado (uno solo, sin fecha).
  const formValidado = esSoloIva ? { ...form, vencimientos: [{ fecha: '', importe: form.monto }] } : form
  const problema = validarGasto(formValidado, esNuevo, deFudo, { candado, conPagos: pideMotivo, pideComprobante: esNuevo, soloIva: esSoloIva && !candado })
  const marca = (c: CampoGasto) => (intento && problema?.campo === c ? 'border-brand-red' : '')
  // Guardar (aunque sea sin cambios) confirma el monto de uno que se repite.
  const porConfirmar = gasto?.recurrente?.aConfirmar === true

  // Pagos y adjuntos: se vuelven a pedir cuando cambian los totales del gasto
  // (las acciones llaman a refresh() y el gasto llega actualizado).
  const gastoId = gasto?.id
  // El error va en línea y no en un toast: el toast cambia en cada render del
  // proveedor y volvería a disparar la carga.
  const cargarDetalle = useCallback(async () => {
    if (!gastoId) return
    setCargandoDetalle(true)
    const r = await detalleGasto(gastoId)
    setCargandoDetalle(false)
    if (!r.ok) { setErrorDetalle(r.error); return }
    setErrorDetalle(null)
    setDetalle({ pagos: armarPagos(r.data.pagos), adjuntos: r.data.adjuntos, vencimientos: r.data.vencimientos })
  }, [gastoId])
  // eslint-disable-next-line react-hooks/set-state-in-effect
  useEffect(() => { void cargarDetalle() }, [cargarDetalle, gasto?.pagado, gasto?.pagos, gasto?.adjuntos])

  function cambiar(parcial: Partial<FormGasto>) {
    if (parcial.monto !== undefined && parcial.vencimientos === undefined) {
      parcial = { ...parcial, vencimientos: ajustarAlMonto(form.vencimientos, parcial.monto) }
    }
    setDuplicados(null)
    const nuevo = { ...form, ...parcial }
    setForm(nuevo)
    // Fuera del actualizador: avisar al padre durante el render es un error de React.
    onCambios(hayCambios(nuevo, inicial) || enEspera.length > 0)
  }

  function elegirArchivos(archivos: File[]) {
    const grandes = archivos.filter(f => f.size > MAX_MB_ARCHIVO * 1024 * 1024)
    if (grandes.length) toast.error(`${grandes.map(f => f.name).join(', ')} pesa${grandes.length > 1 ? 'n' : ''} más de ${MAX_MB_ARCHIVO} MB.`)
    const ok = archivos.filter(f => f.size <= MAX_MB_ARCHIVO * 1024 * 1024)
    if (!ok.length) return
    if (esNuevo) {
      setEnEspera(prev => [...prev, ...ok])
      onCambios(true)
      return
    }
    void subirAdjuntos(gasto.id, ok).then(fallas => {
      if (fallas) toast.error(`No se pudo${fallas > 1 ? 'ieron' : ''} subir ${fallas} archivo${fallas > 1 ? 's' : ''}. Probá de nuevo.`)
      else toast.success(ok.length > 1 ? 'Archivos adjuntados' : 'Archivo adjuntado')
    })
  }

  /** Sube y registra los archivos de un gasto. Devuelve cuántos fallaron. */
  async function subirAdjuntos(id: string, archivos: File[]): Promise<number> {
    setSubiendo(true)
    let fallas = 0
    for (const f of archivos) {
      try {
        const subido = await subirArchivoGasto(id, f, 'adjunto')
        const r = await agregarAdjuntoGasto({ gastoId: id, ...subido })
        if (!r.ok) { fallas++; void borrarArchivoGasto(subido.ruta) }
      } catch {
        fallas++
      }
    }
    setSubiendo(false)
    return fallas
  }

  function quitarAdjunto(a: AdjuntoFila) {
    confirmar({
      titulo: 'Quitar el archivo',
      mensaje: `Se borra "${a.nombre}" de este gasto.`,
      textoConfirmar: 'Quitar',
      peligroso: true,
      onConfirmar: () => startTransition(async () => {
        const r = await quitarAdjuntoGasto(a.id)
        if (!r.ok) { toast.error(r.error); return }
        if (r.data) void borrarArchivoGasto(r.data)
        toast.success('Archivo quitado')
      }),
    })
  }

  /** Elegir un proveedor propone su cuenta y, en un gasto nuevo, los vencimientos de su plazo. */
  function elegirProveedor(p: ProveedorGasto | null) {
    if (p && !listaProveedores.some(x => x.id === p.id)) setNuevos(prev => [...prev, p])
    const anterior = listaProveedores.find(x => x.id === form.proveedorId)
    const cuenta = p?.cuenta && (!form.cuenta || form.cuenta === anterior?.cuenta) ? p.cuenta : form.cuenta
    cambiar({
      proveedorId: p?.id ?? '',
      cuenta,
      ...(esNuevo && p ? { vencimientos: vencimientosSegunComprobante(form.comprobanteTipo, form.fecha, form.monto, p.plazo_dias, p.plazos_cuotas) } : {}),
    })
  }

  const corte = useSinConfirmar('el gasto quedó guardado', onListo, isPending)

  function guardar(forzar = false) {
    setIntento(true)
    if (problema) { toast.error(problema.mensaje); return }
    startTransition(async () => {
      // D2: antes de guardar, ¿hay otro igual del mismo proveedor? Solo avisa.
      if (!forzar && form.proveedorId && form.monto && (esNuevo || hayCambios(form, inicial))) {
        const d = await posiblesDuplicados({
          proveedorId: form.proveedorId, numero: form.comprobanteNumero.trim() || null, monto: form.monto,
          fecha: form.fecha, excluir: gasto?.id ?? null,
        }).catch((e: unknown) => {
          // Todavía no se guardó nada: se puede repetir tranquilo.
          unstable_rethrow(e)
          toast.error(mensajeError(e, 'No pudimos guardar el gasto. Probá de nuevo.'))
          return null
        })
        if (!d) return
        if (d.ok && d.data.length > 0) { setDuplicados(d.data); return }
      }
      setDuplicados(null)
      // El comprobante del pago de un alta ya pagada se sube antes de guardar.
      let comprobanteUrl: string | null = null
      if (esNuevo && form.yaPagado && comprobanteAlta) {
        try {
          comprobanteUrl = (await subirArchivoGasto(`nuevo-${Date.now()}`, comprobanteAlta, 'pago')).ruta
        } catch (e) {
          toast.error(mensajeError(e, 'No se pudo subir el comprobante. Probá de nuevo o guardá el gasto sin él.'))
          return
        }
      }
      const r = await corte.llamar(guardarGasto({
        id: gasto?.id ?? null,
        fecha: form.fecha,
        local: form.local,
        cuenta: form.cuenta,
        proveedorId: form.proveedorId || null,
        monto: form.monto ?? 0,
        formaPago: form.formaPago,
        observaciones: form.observaciones.trim() || null,
        fechaVencimiento: esSoloIva ? null : form.vencimientos[0]?.fecha || null,
        pago: esNuevo && form.yaPagado ? { fechaPago: form.fechaPago, caja: form.caja, comprobanteUrl } : null,
        comprobante: candado || !form.comprobanteTipo ? null : {
          tipo: form.comprobanteTipo,
          numero: form.comprobanteNumero.trim() || null,
          motivo: form.comprobanteTipo === 'sin_factura' ? form.comprobanteMotivo.trim() || null : null,
          ...(conDesglose(form.comprobanteTipo) && form.desglose.neto != null
            ? { neto: form.desglose.neto, iva_21: form.desglose.iva21, iva_10_5: form.desglose.iva105, iva_27: form.desglose.iva27,
                percep_iva: form.desglose.percepIva, percep_iibb: form.desglose.percepIibb, otros: form.desglose.otros }
            : { neto: null, iva_21: null, iva_10_5: null, iva_27: null, percep_iva: null, percep_iibb: null, otros: null }),
        },
        sinProveedorMotivo: form.proveedorId || !form.sinProveedor ? null : form.sinProveedorMotivo.trim(),
        periodo: form.periodo || null,
        reparto: repartoParaGuardar(form.repartir, form.reparto, form.repartoModo),
        // Una NC va con un solo vencimiento (la base también lo asegura).
        vencimientos: (form.comprobanteTipo === 'NC' ? [{ fecha: form.fecha, importe: form.monto }] : formValidado.vencimientos)
          .map(v => ({ fecha: v.fecha || null, importe: v.importe ?? 0 })),
        motivo: pideMotivo ? form.motivoCambio.trim() : null,
      }))
      // El comprobante ya subido no se borra: si el gasto quedó guardado, lo está usando.
      if (!r) return
      if (!r.ok) {
        if (comprobanteUrl) void borrarArchivoGasto(comprobanteUrl)
        toast.error(r.error)
        return
      }
      toast.success(esNuevo
        ? (esSoloIva ? 'Comprobante cargado · suma en la posición de IVA'
          : form.yaPagado ? 'Gasto cargado y pagado' : 'Gasto cargado · queda pendiente de pago')
        : porConfirmar && !conCambios ? 'Monto confirmado' : 'Cambios guardados')
      if (esNuevo && enEspera.length) {
        const fallas = await subirAdjuntos(r.data, enEspera)
        if (fallas) toast.error(`El gasto se guardó, pero ${fallas} archivo${fallas > 1 ? 's no se pudieron' : ' no se pudo'} subir. Abrilo y adjuntalo de nuevo.`)
      }
      onListo()
    })
  }

  function anularPago(pagoId: string, motivo: string) {
    startTransition(async () => {
      const r = await anularPagoGasto(pagoId, motivo)
      if (!r.ok) { toast.error(r.error); return }
      toast.success('Pago anulado: quedó en el historial')
    })
  }

  /** D4: un gasto no se borra; se anula con motivo y queda en el historial. */
  function anular() {
    if (!gasto) return
    const motivo = motivoNoAnular(gasto)
    if (motivo) { toast.error(motivo); return }
    if (!motivoAnular.trim()) { toast.error('Contá por qué se anula el gasto.'); return }
    startTransition(async () => {
      const r = await anularGasto(gasto.id, motivoAnular)
      if (!r.ok) { toast.error(r.error); return }
      toast.success('Gasto anulado: quedó en el historial')
      onListo()
    })
  }

  const sePuedeAnular = gasto != null && motivoNoAnular(gasto) == null
  const unidades = locales

  return (
    <div className="space-y-5">
      {gasto?.anulado && (
        <p role="status" className="rounded-xl bg-danger-bg px-3 py-2 text-sm text-text">
          <strong>Anulado</strong> el {formatearFechaHora(gasto.anulado.en)}{gasto.anulado.por ? ` por ${gasto.anulado.por}` : ''}.
          {gasto.anulado.motivo && <> Motivo: {gasto.anulado.motivo}</>}
        </p>
      )}
      {soloLectura && (
        <p role="status" className="rounded-xl border border-border bg-surface2 px-3 py-2 text-sm text-muted">
          Estás viendo este gasto. Para cargar o cambiar gastos hace falta «Cargar y editar gastos».
        </p>
      )}
      {gasto?.espera && !soloLectura && <EsperaFudo gasto={gasto} hoy={hoy} ocupado={ocupado} onListo={onListo} />}
      {gasto && (
        <SeccionPagos
          gasto={gasto}
          pagos={detalle?.pagos ?? null}
          vencimientos={detalle?.vencimientos ?? null}
          cargando={cargandoDetalle}
          actualizando={actualizando}
          demora={demora}
          onActualizar={() => { if (revisar()) setAntesDelPago(null) }}
          ocupado={ocupado}
          conCambios={conCambios}
          onPagar={puedePagar ? () => { setPagando(true); onPagando?.(gasto) } : undefined}
          puedeAnular={puedePagar || puedeAnularGasto}
          onAnular={anularPago}
        />
      )}
      {errorDetalle && (
        <p className="flex flex-wrap items-center gap-2 text-sm text-brand-red">
          {errorDetalle}
          <button type="button" onClick={() => void cargarDetalle()} className={botonTexto}>Reintentar</button>
        </p>
      )}

      {/* Sin «Cargar y editar gastos» todo lo que sigue queda deshabilitado (los links a archivos siguen andando). */}
      <fieldset disabled={soloLectura} className="m-0 min-w-0 space-y-5 border-0 p-0">

      {gasto?.recurrente && (
        <div className="space-y-1 rounded-xl border border-border px-4 py-3 text-sm">
          <p className="flex flex-wrap items-center gap-x-2 font-medium text-text">
            <IconRepeat size={16} className="shrink-0 text-accent-fg" aria-hidden />
            Se repite cada mes
            {gasto.recurrente.periodo && <span className="font-normal text-muted">· {gasto.recurrente.periodo.split('-').reverse().join('/')}</span>}
            <Link href="/admin/gastos/recurrentes" className="font-normal text-muted underline decoration-accent decoration-2 underline-offset-4">ver la plantilla</Link>
          </p>
          {gasto.recurrente.aConfirmar && (
            <p className="flex items-start gap-1.5 text-xs font-semibold text-warning">
              <IconAlertTriangle size={14} className="mt-0.5 shrink-0" aria-hidden />
              El monto se copió del mes anterior: confirmalo o corregilo cuando llegue la factura.
            </p>
          )}
        </div>
      )}

      {gasto?.fudo && (
        <div className="space-y-1 rounded-xl border border-border px-4 py-3 text-sm">
          <p className="flex flex-wrap items-center gap-x-2 font-medium text-text">
            <IconBuildingStore size={16} className="shrink-0 text-accent-fg" aria-hidden />
            Cargado en Fudo de {gasto.local}
            {gasto.fudo.descripcion && <span className="font-normal text-muted">· {gasto.fudo.descripcion}</span>}
          </p>
          <p className="text-xs text-muted">
            {[gasto.fudo.proveedor && `Proveedor en Fudo: ${gasto.fudo.proveedor}`, gasto.fudo.categoria && `categoría en Fudo: ${gasto.fudo.categoria}`].filter(Boolean).join(' · ')}
          </p>
          <p className="text-xs text-muted">Acá se clasifica y se paga. El monto, la fecha y el proveedor se corrigen en Fudo; la app nunca cambia nada allá.</p>
          {gasto.fudo.revisar && (
            <p className="flex items-start gap-1.5 pt-1 text-xs font-semibold text-warning">
              <IconAlertTriangle size={14} className="mt-0.5 shrink-0" aria-hidden />
              Cambió en Fudo después de pagarlo acá (se canceló, ya no figura o bajó el monto). Revisá los pagos.
            </p>
          )}
        </div>
      )}

      {gasto?.revisarCuenta && gasto.estado !== 'Anulado' && (
        <div className="flex flex-wrap items-center justify-between gap-2 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm text-warning">
          <span className="min-w-0">
            Lo cargó el local con la cuenta <b>{gasto.cuentaNombre || gasto.cuenta}</b>. Si está bien, confirmala; si no, cambiala abajo y guardá.
          </span>
          {!soloLectura && (
            <button type="button" disabled={isPending}
              onClick={() => startTransition(async () => {
                const r = await confirmarCuentaGasto(gasto.id)
                if (!r.ok) { toast.error(r.error); return }
                toast.success('Cuenta confirmada')
              })}
              className="presionable min-h-11 rounded-xl border border-warning px-3 text-sm font-semibold text-warning disabled:opacity-50">
              Confirmar la cuenta
            </button>
          )}
        </div>
      )}

      {gasto?.factura && (
        <p className="flex min-h-11 flex-wrap items-center gap-x-2 gap-y-1 rounded-xl border border-border px-4 py-2.5 text-sm text-text">
          <IconReceipt size={16} className="shrink-0 text-accent-fg" aria-hidden />
          Salió de la factura{' '}
          <LinkEntidad entidad={{ tipo: 'factura', id: gasto.factura.id }} className="font-semibold">{gasto.factura.numero}</LinkEntidad>
          {gasto.factura.codigoPedido && (
            <span className="text-muted">
              · pedido{' '}
              {gasto.factura.pedidoId
                ? <LinkEntidad entidad={{ tipo: 'pedido', id: gasto.factura.pedidoId }}>{gasto.factura.codigoPedido}</LinkEntidad>
                : <span className="font-mono tabular-nums">{gasto.factura.codigoPedido}</span>}
            </span>
          )}
        </p>
      )}

      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Fecha del gasto" obligatorio>
          {deFudo ? (
            <p className="flex min-h-11 items-center gap-2 text-sm text-text">
              {formatearFecha(form.fecha)} <IconLock size={14} className="text-muted" aria-label="La manda Fudo" />
            </p>
          ) : (
            <DatePicker
              ariaLabel="Fecha del gasto"
              value={form.fecha}
              onChange={fecha => cambiar({ fecha })}
              className={`${controlClass} min-h-11 ${marca('fecha')}`}
            />
          )}
        </Field>
        <Field label="Monto" obligatorio>
          {candado ? (
            <p className="flex min-h-11 items-center gap-2 text-lg font-bold tabular-nums text-text">
              {formatearMonedaExacta(form.monto ?? 0)} <IconLock size={14} className="text-muted" aria-label={deFudo ? 'Lo manda Fudo' : 'Sale de la factura'} />
            </p>
          ) : (
            <CampoImporte
              value={form.monto}
              onChange={monto => cambiar({ monto })}
              placeholder="0"
              ariaLabel="Monto del gasto en pesos"
              className={`${controlClass} min-h-11 text-right text-base font-semibold tabular-nums ${marca('monto')}`}
            />
          )}
        </Field>
        <Field label="Local" obligatorio>
          {deFudo ? (
            <p className="flex min-h-11 items-center gap-2 text-sm text-text">
              {form.local} <IconLock size={14} className="text-muted" aria-label="Lo manda Fudo" />
            </p>
          ) : (
          <select
            aria-label="Local al que corresponde el gasto"
            value={form.local}
            onChange={e => cambiar({ local: e.target.value })}
            className={`${controlClass} min-h-11 ${marca('local')}`}
          >
            <option value="">Elegí el local…</option>
            {locales.map(l => <option key={l} value={l}>{l}</option>)}
            {form.local && !locales.includes(form.local) && <option value={form.local}>{form.local}</option>}
          </select>
          )}
        </Field>
        {/* El reparto va pegado al local: es la misma pregunta (a qué unidad se carga el gasto). */}
        <div className="sm:col-span-2 -mt-2">
          <SeccionReparto
            repartir={form.repartir}
            modo={form.repartoModo}
            lineas={form.reparto}
            monto={form.monto}
            local={form.local}
            unidades={unidades}
            onCambio={c => cambiar(c)}
            invalido={marca('reparto') !== ''}
          />
        </div>
        <div className="sm:col-span-2">
          <Field label="Proveedor" obligatorio={!candado}>
            {candado ? (
              <p className="flex min-h-11 items-center gap-2 text-sm text-text">
                {gasto?.proveedor ?? gasto?.fudo?.proveedor ?? 'Sin proveedor'} <IconLock size={14} className="text-muted" aria-label={deFudo ? 'Lo manda Fudo' : 'Sale de la factura'} />
              </p>
            ) : (
              <CampoProveedor
                proveedores={listaProveedores}
                value={form.proveedorId}
                proveedorActual={inicial.proveedorId}
                onElegir={elegirProveedor}
                sinProveedor={form.sinProveedor}
                motivo={form.sinProveedorMotivo}
                onSinProveedor={v => cambiar({ sinProveedor: v, ...(v ? { proveedorId: '' } : {}) })}
                onMotivo={sinProveedorMotivo => cambiar({ sinProveedorMotivo })}
                cuentas={cuentas}
                invalido={marca('proveedor') !== ''}
                disabled={ocupado}
              />
            )}
          </Field>
        </div>
        <div className="sm:col-span-2">
          <Field label="Cuenta" obligatorio={!deFudo}>
            <CampoCuenta
              cuentas={cuentas}
              value={form.cuenta}
              onChange={cuenta => cambiar({ cuenta })}
              actual={gasto?.cuenta ? { codigo: gasto.cuenta, nombre: gasto.cuentaNombre } : null}
              permitirVacio={deFudo}
              invalido={marca('cuenta') !== ''}
              nota={gasto?.cuentaAutomatica && form.cuenta === gasto.cuenta
                ? `La puso sola la equivalencia de "${gasto.fudo?.categoria ?? gasto.fudo?.proveedor ?? ''}" (Fudo). Si la cambiás, queda la tuya.`
                : null}
            />
          </Field>
        </div>
        <CampoPeriodo periodo={form.periodo} fecha={form.fecha} onCambio={periodo => cambiar({ periodo })} invalido={marca('periodo') !== ''} />
        {/* G9: un gasto en espera no suma, así que se puede editar aunque su mes esté cerrado. */}
        {gasto?.espera?.tipo !== 'gasto' && (
          <div className="sm:col-span-2 empty:hidden">
            <AvisoMesCerrado fecha={form.periodo || form.fecha} />
            {gasto && (gasto.periodo || gasto.fecha) && (form.periodo || form.fecha).slice(0, 7) !== (gasto.periodo || gasto.fecha).slice(0, 7) && (
              <AvisoMesCerrado fecha={gasto.periodo || gasto.fecha} className="mt-2" />
            )}
          </div>
        )}
        <div className="sm:col-span-2">
          {form.comprobanteTipo === 'NC' ? (
            <p className="text-sm text-muted">Una nota de crédito no tiene vencimientos: queda a favor y se descuenta entera al pagarle al proveedor.</p>
          ) : esSoloIva ? null : (
            <SeccionVencimientos vencimientos={form.vencimientos} fecha={form.fecha} monto={form.monto}
              onCambio={vencimientos => cambiar({ vencimientos })} invalido={marca('vencimientos') !== ''} />
          )}
        </div>
      </div>

      {!candado && (
        <SeccionComprobante
          tipo={form.comprobanteTipo}
          numero={form.comprobanteNumero}
          motivo={form.comprobanteMotivo}
          desglose={form.desglose}
          monto={form.monto}
          onCambio={c => cambiar(c.comprobanteTipo === 'NC' ? { ...c, yaPagado: false, vencimientos: [{ fecha: form.fecha, importe: form.monto }] } : c)}
          // Con pagos no se pasa a NC: el pago quedaría adentro de algo a favor (la base también lo rechaza).
          ncBloqueada={tienePagos(gasto) && gasto?.comprobante?.tipo !== 'NC'}
          invalido={marca('comprobante') !== ''}
          desgloseInvalido={marca('desglose') !== ''}
          desgloseObligatorio={esSoloIva}
        />
      )}

      {bloqueo && <p className="-mt-2 text-xs text-muted">{bloqueo}</p>}

      {deFudo ? (
        <Field label="Forma de pago en Fudo">
          <p className="flex min-h-11 items-center gap-2 text-sm text-text">{form.formaPago} <IconLock size={14} className="text-muted" aria-label="La manda Fudo" /></p>
        </Field>
      ) : esSoloIva ? null : (
        <Field label="Forma de pago prevista" obligatorio>
          <ChipGroup opciones={opcionesForma(formasPago, gasto?.formaPago)} value={form.formaPago} onChange={formaPago => cambiar({ formaPago })} />
        </Field>
      )}

      <Field label="Observaciones">
        <textarea
          aria-label="Observaciones del gasto"
          rows={2}
          maxLength={500}
          value={form.observaciones}
          onChange={e => cambiar({ observaciones: e.target.value })}
          placeholder="Lo que quieras recordar de este gasto"
          className={`${controlClass} py-2`}
        />
      </Field>

      <SeccionAdjuntos
        adjuntos={detalle?.adjuntos ?? []}
        enEspera={enEspera}
        ocupado={ocupado}
        onElegir={elegirArchivos}
        onQuitar={quitarAdjunto}
        onQuitarEnEspera={i => setEnEspera(prev => prev.filter((_, j) => j !== i))}
      />

      {esNuevo && form.comprobanteTipo !== 'NC' && !esSoloIva && (
        <div className="space-y-3 rounded-xl border border-border px-4 py-3">
          <label className="flex min-h-11 cursor-pointer items-center gap-3 text-sm font-medium text-text">
            <input
              type="checkbox"
              checked={form.yaPagado}
              onChange={e => cambiar({ yaPagado: e.target.checked })}
              className="size-5 shrink-0 cursor-pointer accent-accent"
            />
            Ya está pagado
          </label>
          {form.yaPagado ? (
            <div className="space-y-4">
              <div className="grid gap-4 sm:grid-cols-2">
                <Field label="Fecha del pago" obligatorio>
                  <DatePicker
                    ariaLabel="Fecha del pago"
                    value={form.fechaPago}
                    max={hoyISO()}
                    onChange={fechaPago => cambiar({ fechaPago })}
                    className={`${controlClass} min-h-11 ${marca('fechaPago')}`}
                  />
                </Field>
                <AvisoMesCerrado fecha={form.fechaPago} className="sm:col-span-2" />
                <Field label="Cuenta" obligatorio ayuda={cuentasYaPagado.length ? undefined : `Con ${form.formaPago || 'esa forma'} no se carga como pagado: cargalo pendiente y pagalo desde la Agenda.`}>
                  <select
                    aria-label="Cuenta de la que salió la plata"
                    value={cuentasYaPagado.some(c => c.nombre === form.caja) ? form.caja : ''}
                    onChange={e => cambiar({ caja: e.target.value })}
                    className={`${controlClass} min-h-11 ${marca('caja')}`}
                  >
                    <option value="">{cuentasYaPagado.length ? 'Elegí la cuenta…' : 'No hay cuentas para esta forma'}</option>
                    {cuentasYaPagado.map(c => <option key={c.id} value={c.nombre}>{c.nombre}{c.unidad ? ` · ${c.unidad}` : ''}</option>)}
                  </select>
                </Field>
              </div>
              <Field label="Comprobante del pago" ayuda={`Opcional. Foto o PDF de hasta ${MAX_MB_ARCHIVO} MB.`}>
                {comprobanteAlta ? (
                  <div className="flex min-h-11 items-center gap-3 rounded-xl border border-border bg-surface2 px-3 py-2">
                    <IconFileText size={18} className="shrink-0 text-accent-fg" aria-hidden />
                    <span className="min-w-0 flex-1 truncate text-sm text-text">{comprobanteAlta.name}</span>
                    <button type="button" onClick={() => setComprobanteAlta(null)} disabled={ocupado} aria-label="Quitar el comprobante"
                      className="presionable flex size-11 shrink-0 items-center justify-center rounded-xl text-muted hover:bg-surface hover:text-brand-red">
                      <IconX size={16} aria-hidden />
                    </button>
                  </div>
                ) : (
                  <label className="presionable flex min-h-11 cursor-pointer items-center gap-3 rounded-xl border border-dashed border-border px-4 py-3 text-sm text-muted transition-colors hover:border-accent hover:text-text focus-within:border-accent">
                    <IconPaperclip size={17} className="shrink-0" aria-hidden />
                    Adjuntar la foto o el PDF del pago
                    <input
                      type="file"
                      accept={TIPOS_ARCHIVO}
                      className="sr-only"
                      onChange={e => {
                        const f = e.target.files?.[0] ?? null
                        if (f && f.size > MAX_MB_ARCHIVO * 1024 * 1024) { toast.error(`El comprobante pesa más de ${MAX_MB_ARCHIVO} MB.`); return }
                        setComprobanteAlta(f)
                      }}
                    />
                  </label>
                )}
              </Field>
            </div>
          ) : (
            <p className="text-xs text-muted">Si no lo tildás, queda en Pendientes de pago hasta que lo pagues.</p>
          )}
        </div>
      )}

      {gasto?.creadoPor && (
        <p className="text-xs text-muted">Lo cargó {gasto.creadoPor}.</p>
      )}

      {!esNuevo && pideMotivo && (
        <Field label="Motivo del cambio" obligatorio ayuda="Este gasto ya tiene pagos: lo que cambies queda en el historial con este motivo.">
          <input aria-label="Motivo del cambio" value={form.motivoCambio} onChange={e => cambiar({ motivoCambio: e.target.value })}
            maxLength={300} className={`${controlClass} min-h-11 ${marca('motivoCambio')}`} />
        </Field>
      )}

      {duplicados && duplicados.length > 0 && (
        <div role="alert" className="space-y-2 rounded-xl border border-warning bg-warning-bg px-3 py-3 text-sm text-text">
          <p className="flex items-center gap-2 font-semibold text-warning"><IconAlertTriangle size={16} aria-hidden /> Puede estar repetido</p>
          <ul className="space-y-1 text-xs">
            {duplicados.map(d => (
              <li key={d.id}>
                {d.motivo === 'numero' ? `Mismo número ${d.comprobante_numero ?? ''}` : 'Mismo importe a menos de 7 días'}:
                {' '}{formatearMonedaExacta(Number(d.monto))} · {d.local} · {formatearFecha(d.fecha)}
              </li>
            ))}
          </ul>
          <div className="flex flex-wrap gap-2">
            <button type="button" onClick={() => guardar(true)} disabled={ocupado || corte.revisando} className={botonSecundario}>Guardar igual</button>
            <button type="button" onClick={() => setDuplicados(null)} disabled={ocupado} className={botonTexto}>Revisar</button>
          </div>
        </div>
      )}

      </fieldset>

      {gasto && !esNuevo && veHistorial && (
        <HistorialCambios tabla="gastos" registroId={gasto.id} etiquetas={ETIQUETAS_HISTORIAL} campos={CAMPOS_HISTORIAL}
          sinUsuario={gasto.origen === 'fudo' ? 'Sincronización de Fudo' : 'Sistema'}
          valores={{
            cuenta: c => { const x = cuentas.find(y => y.codigo === c); return x ? `${c} ${x.nombre}` : c },
            proveedor_id: id => proveedores.find(p => p.id === id)?.nombre ?? (id === gasto.proveedorId ? gasto.proveedor ?? 'Proveedor' : 'Otro proveedor'),
            monto: m => formatearMonedaExacta(Number(m)),
            fecha: f => formatearFecha(f),
            fecha_vencimiento: f => formatearFecha(f),
            periodo: p => /^\d{4}-\d{2}$/.test(p) ? nombreMesCorto(p) : p,
            comprobante_tipo: t => COMPROBANTE_HISTORIAL[t] ?? t,
          }} />
      )}

      {/* Anular va al final del contenido y no en el pie fijo, lejos de Guardar. */}
      {sePuedeAnular && puedeAnularGasto && (
        anulando ? (
          <div className="space-y-2 rounded-xl border border-border p-3">
            <Field label="Por qué se anula" obligatorio ayuda="El gasto deja de sumar, pero queda en el historial con este motivo.">
              <input aria-label="Motivo de la anulación" value={motivoAnular} onChange={e => setMotivoAnular(e.target.value)} maxLength={300}
                className={`${controlClass} min-h-11`} autoFocus />
            </Field>
            <div className="flex flex-wrap gap-2">
              <button type="button" onClick={anular} disabled={ocupado || !motivoAnular.trim()}
                className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-brand-red px-4 text-sm font-semibold text-white disabled:opacity-50">
                <IconCircleX size={15} aria-hidden /> Anular gasto
              </button>
              <button type="button" onClick={() => { setAnulando(false); setMotivoAnular('') }} disabled={ocupado} className={botonTexto}>Cancelar</button>
            </div>
          </div>
        ) : (
          <button type="button" onClick={() => setAnulando(true)} disabled={ocupado}
            className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl px-4 text-sm font-semibold text-text hover:bg-danger-bg disabled:opacity-50">
            <IconCircleX size={15} className="text-brand-red" aria-hidden /> Anular gasto
          </button>
        )
      )}

      <div className="sticky -bottom-4 -mx-4 -mb-4 border-t border-border bg-surface px-4 pt-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:static sm:mx-0 sm:mb-0 sm:flex sm:flex-wrap sm:items-center sm:bg-transparent sm:px-0 sm:pb-0">
        <AvisoSinConfirmar estado={corte} className="mb-3 sm:basis-full" />
        <div className="grid grid-cols-2 gap-2 sm:ml-auto sm:flex">
          <button type="button" onClick={corte.aviso ? corte.revisarYCerrar : onCancelar} disabled={ocupado || corte.revisando} className={botonSecundario}>
            {corte.aviso ? 'Cerrar y revisar' : !soloLectura && (esNuevo || conCambios) ? 'Cancelar' : 'Cerrar'}
          </button>
          {!soloLectura && <button type="button" onClick={() => guardar()} disabled={ocupado || corte.revisando || (!esNuevo && !conCambios && !porConfirmar)} className={botonPrimario}>
            {ocupado ? <Puntos /> : esNuevo || porConfirmar ? <IconCircleCheck size={16} aria-hidden /> : <IconDeviceFloppy size={16} aria-hidden />}
            {esNuevo ? 'Guardar gasto' : porConfirmar && !conCambios ? 'Confirmar monto' : 'Guardar cambios'}
          </button>}
        </div>
      </div>

      {gasto && (
        <RegistrarPago
          open={pagando}
          proveedor={gasto.proveedor ?? gasto.titulo}
          proveedorId={gasto.proveedorId}
          items={[{
            gastoId: gasto.id,
            esNc: false,
            saldo: gasto.saldo,
            vence: proximoVencimiento(detalle?.vencimientos) ?? gasto.fechaVencimiento ?? gasto.fecha,
            fecha: gasto.fecha,
            titulo: gasto.cuentaNombre || gasto.titulo,
            descripcion: gasto.fudo?.descripcion || gasto.observaciones || null,
            comprobante: comprobanteCorto(gasto.comprobante?.tipo ?? null, gasto.comprobante?.numero ?? null),
            local: gasto.local,
            deFudo,
            compraInterna: gasto.usoGastos === 'compra_interna',
            cuotas: detalle?.vencimientos.filter(v => v.saldo > 0).map(v => ({ nro: v.nro, vence: v.fecha, saldo: v.saldo })),
          }]}
          cuentas={pagoCatalogos.cuentas}
          formas={pagoCatalogos.formas}
          formaInicial={gasto.formaPago}
          hoy={hoy}
          onCerrar={() => { setPagando(false); onPagando?.(null) }}
          onListo={() => { setAntesDelPago({ pagado: gasto.pagado, pagos: gasto.pagos }); void cargarDetalle() }}
          onSinConfirmar={revisar}
        />
      )}
    </div>
  )
}
