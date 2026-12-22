'use client'

import { useEffect, useRef, useState, useTransition } from 'react'
import { useRouter } from 'next/navigation'
import Link from 'next/link'
import { IconLock,
  IconAlertTriangle, IconArrowLeft, IconArrowsExchange, IconBuildingBank, IconBuildingStore, IconCash, IconCashPlus, IconChevronLeft,
  IconChevronRight, IconCreditCard, IconPlus, IconRefresh, IconScale, IconWallet,
} from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import KpiCard from '@/components/ui/KpiCard'
import EmptyState from '@/components/ui/EmptyState'
import Modal from '@/components/ui/Modal'
import { ChipGroup } from '@/components/ui/Chip'
import { controlClass } from '@/components/ui/Field'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { useToast } from '@/components/ui/ProveedorUI'
import { puede, puedePantalla } from '@/lib/permisos/acceso'
import { formatearFecha, formatearFechaHora, formatearMonedaExacta } from '@/lib/formato'
import { TIPOS_CUENTA, type TipoCuenta } from '@/lib/gastos/formas'
import { anularDocumento, avisoCobrosMesCerradoVisto } from '../acciones'
import { nombrePeriodo } from '@/lib/gastos/periodos'
import ModalMover from './ModalMover'
import ModalAjuste from './ModalAjuste'
import ModalIngreso from './ModalIngreso'
import { TIPOS_LINEA, type CobrosFudoEstado, type CuentaPlanIngreso, type CuentaResumen, type LineaCuenta, type PagoSinCuenta } from './tipos'

const ICONO_TIPO: Record<string, typeof IconCash> = {
  efectivo: IconCash, banco: IconBuildingBank, mercado_pago: IconWallet, tarjeta: IconCreditCard, otra: IconWallet,
}

const tipoCuenta = (t: string) => TIPOS_CUENTA[t as TipoCuenta] ?? t
const fechaCorta = (f: string) => new Date(`${f}T12:00:00`).toLocaleDateString('es-AR', { day: '2-digit', month: '2-digit', year: '2-digit' })

function nombreMes(mes: string): string {
  const t = new Date(`${mes}-15T12:00:00`).toLocaleDateString('es-AR', { month: 'long', year: 'numeric' }).replace(' de ', ' ')
  return t.charAt(0).toUpperCase() + t.slice(1)
}
function sumarMes(mes: string, n: number): string {
  const [a, m] = mes.split('-').map(Number)
  const d = new Date(Date.UTC(a, m - 1 + n, 1))
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`
}

/** Datos de la cuenta en una línea: tipo, banco y alias. */
function extraDe(c: CuentaResumen): string {
  return [c.banco, c.alias_cbu].filter(Boolean).join(' · ')
}

export default function CuentasClient({
  cuentas, errorCarga, ordenUnidades, cuentaId, mes, mesHoy, hoy, lineas, errorLineas, sinCuenta, cobrosFudo, planIngreso,
}: {
  cuentas: CuentaResumen[]
  errorCarga: string | null
  ordenUnidades: string[]
  cuentaId: string | null
  mes: string
  mesHoy: string
  hoy: string
  lineas: LineaCuenta[] | null
  errorLineas: string | null
  sinCuenta: PagoSinCuenta[]
  cobrosFudo: CobrosFudoEstado
  planIngreso: CuentaPlanIngreso[]
}) {
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const [modal, setModal] = useState<'mover' | 'ajustar' | 'ingreso' | null>(null)
  const cuenta = cuentaId ? cuentas.find(c => c.id === cuentaId) ?? null : null

  const acciones = (
    <>
      <AyudaLink seccion="admin" ancla="tesoreria-cuentas" />
      {gestiona && (
        <>
          <button
            type="button"
            onClick={() => setModal('mover')}
            className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2"
          >
            <IconArrowsExchange size={16} aria-hidden /> Transferir entre cuentas
          </button>
          {/* T6: aportes y préstamos entran desde afuera, con su cuenta del plan. */}
          <button
            type="button"
            onClick={() => setModal('ingreso')}
            className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2"
          >
            <IconCashPlus size={16} aria-hidden /> Registrar un ingreso
          </button>
          {/* 22-12 (Nico): agregar una cuenta sin buscar dónde se parametriza (si puede abrir Parámetros › Cuentas). */}
          {(acceso?.esAdmin || puedePantalla(acceso, 'cajas')) && <Link
            href="/admin/cajas?nueva=1"
            className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2"
          >
            <IconPlus size={16} aria-hidden /> Agregar cuenta
          </Link>}
          <button
            type="button"
            onClick={() => setModal('ajustar')}
            className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-semibold text-black hover:opacity-90"
          >
            <IconScale size={16} aria-hidden /> Ajustar saldo
          </button>
        </>
      )}
    </>
  )

  return (
    <div className="space-y-6">
      {cuentaId ? (
        <Detalle cuenta={cuenta} acciones={acciones} mes={mes} mesHoy={mesHoy} lineas={lineas} errorLineas={errorLineas} gestiona={gestiona}
          sinCuenta={sinCuenta.filter(p => p.cuenta_id === cuentaId)} />
      ) : (
        <Lista cuentas={cuentas} errorCarga={errorCarga} ordenUnidades={ordenUnidades} acciones={acciones} sinCuenta={sinCuenta}
          fudo={<CobrosFudo estado={cobrosFudo} />} />
      )}
      {/* En el detalle de una cuenta también se traen los cobros (va abajo). */}
      {cuentaId && <CobrosFudo estado={cobrosFudo} />}
      {gestiona && (
        <>
          <ModalMover open={modal === 'mover'} onClose={() => setModal(null)} cuentas={cuentas} hoy={hoy} origenSugerido={cuenta?.id ?? null} />
          <ModalAjuste open={modal === 'ajustar'} onClose={() => setModal(null)} cuentas={cuentas} hoy={hoy} cuentaSugerida={cuenta?.id ?? null} />
          <ModalIngreso open={modal === 'ingreso'} onClose={() => setModal(null)} cuentas={cuentas} plan={planIngreso} hoy={hoy} cuentaSugerida={cuenta?.id ?? null} />
        </>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------- lista

function Lista({ cuentas, errorCarga, ordenUnidades, acciones, sinCuenta, fudo }: {
  cuentas: CuentaResumen[]
  errorCarga: string | null
  ordenUnidades: string[]
  acciones: React.ReactNode
  sinCuenta: PagoSinCuenta[]
  fudo: React.ReactNode
}) {
  const activas = cuentas.filter(c => c.activo)
  const conSaldo = activas.filter(c => c.saldo != null)
  const disponible = conSaldo.filter(c => c.tipo !== 'tarjeta').reduce((s, c) => s + (c.saldo ?? 0), 0)
  const efectivo = conSaldo.filter(c => c.tipo === 'efectivo').reduce((s, c) => s + (c.saldo ?? 0), 0)
  const tarjetas = activas.filter(c => c.tipo === 'tarjeta')
  const deudaTarjeta = -tarjetas.filter(c => c.saldo != null).reduce((s, c) => s + (c.saldo ?? 0), 0)
  const sinSaldo = activas.filter(c => c.saldo_inicial == null)

  // Por unidad, en el orden de Unidades; las sin unidad al final.
  const pos = (u: string | null) => (u == null ? Number.MAX_SAFE_INTEGER : (ordenUnidades.indexOf(u) + 1 || Number.MAX_SAFE_INTEGER - 1))
  const por = new Map<string | null, CuentaResumen[]>()
  for (const c of activas) por.set(c.unidad, [...(por.get(c.unidad) ?? []), c])
  const grupos = [...por.entries()].sort((a, b) => pos(a[0]) - pos(b[0]))

  return (
    <>
      <PageHeader icono={IconBuildingBank} titulo="Cuentas" descripcion="Cajas, bancos, Mercado Pago y tarjetas, con su saldo al día." acciones={acciones} />

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
        <KpiCard icon={<IconWallet size={18} aria-hidden />} label="Disponible" value={formatearMonedaExacta(disponible)} detalle="bancos, Mercado Pago y cajas" />
        <KpiCard icon={<IconCash size={18} aria-hidden />} label="Efectivo en cajas" value={formatearMonedaExacta(efectivo)} detalle="fábrica y locales" />
        <div className="sm:col-span-2 xl:col-span-1">
          <KpiCard
            icon={<IconCreditCard size={18} aria-hidden />}
            label="Tarjeta a pagar"
            value={formatearMonedaExacta(deudaTarjeta)}
            detalle={tarjetas.length ? tarjetas.map(t => t.nombre).join(' · ') : 'Sin tarjetas cargadas'}
            tono={deudaTarjeta > 0 ? 'alerta' : 'neutro'}
          />
        </div>
      </div>

      {sinSaldo.length > 0 && (
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-xl border border-warning bg-warning-bg px-4 py-2 text-sm font-medium text-warning">
          <IconAlertTriangle size={16} className="shrink-0" aria-hidden />
          <span className="min-w-48 flex-1">
            {sinSaldo.length === 1 ? '1 cuenta no tiene' : `${sinSaldo.length} cuentas no tienen`} saldo inicial: no suman hasta que lo cargues.
          </span>
          <Link href="/admin/cajas" className="presionable inline-flex min-h-11 items-center font-semibold underline decoration-2 underline-offset-4">
            Cargarlo en Parámetros › Cuentas
          </Link>
        </div>
      )}

      <AvisoSinCuenta pagos={sinCuenta} />
      {fudo}

      {activas.length === 0 && !errorCarga ? (
        <EmptyState icono={IconBuildingBank} titulo="Todavía no hay cuentas" descripcion="Cargalas en Parámetros › Cuentas, con su saldo inicial." />
      ) : (
        <div className="space-y-5">
          {grupos.map(([unidad, cs]) => (
            <section key={unidad ?? '—'} aria-label={unidad ?? 'Sin unidad'} className="space-y-2">
              <h2 className="flex items-center gap-2 text-sm font-semibold text-muted">
                <IconBuildingStore size={16} aria-hidden /> {unidad ?? 'Sin unidad'}
                <span className="font-normal">· {cs.length === 1 ? '1 cuenta' : `${cs.length} cuentas`}</span>
              </h2>
              <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
                {cs.map(c => <FilaCuenta key={c.id} c={c} />)}
              </ul>
            </section>
          ))}
        </div>
      )}
    </>
  )
}

function FilaCuenta({ c }: { c: CuentaResumen }) {
  const Icono = ICONO_TIPO[c.tipo] ?? IconWallet
  const extra = extraDe(c)
  return (
    <li>
      <Link
        href={`/admin/tesoreria/cuentas?cuenta=${c.id}`}
        className="presionable flex min-h-16 items-center gap-3 px-4 py-3 hover:bg-surface2"
      >
        <span className="flex h-9 w-9 shrink-0 items-center justify-center rounded-lg bg-surface2 text-accent">
          <Icono size={18} aria-hidden />
        </span>
        <span className="min-w-0 flex-1">
          <span className="block font-medium text-text">{c.nombre}</span>
          <span className="block text-xs text-muted">
            {tipoCuenta(c.tipo)}{extra ? ` · ${extra}` : ''} · {c.ultimo_ajuste ? `Último ajuste ${fechaCorta(c.ultimo_ajuste)}` : 'Sin ajustes todavía'}
          </span>
          {/* En el celular la etiqueta va debajo: a la derecha le comía el ancho al nombre. */}
          {c.saldo == null && <EtiquetaSinSaldo className="mt-1.5 inline-block sm:hidden" />}
        </span>
        {c.saldo == null ? (
          <EtiquetaSinSaldo className="hidden shrink-0 sm:inline-block" />
        ) : (
          <span className="shrink-0 text-right">
            <span className={`block font-semibold tabular-nums ${c.saldo < 0 && c.tipo !== 'tarjeta' ? 'text-brand-red' : 'text-text'}`}>
              {formatearMonedaExacta(c.tipo === 'tarjeta' ? -c.saldo : c.saldo)}
            </span>
            <span className="block text-xs text-muted">{c.tipo === 'tarjeta' ? 'a pagar' : 'saldo'}</span>
          </span>
        )}
      </Link>
    </li>
  )
}

/**
 * Pagos que no descuentan de ninguna cuenta porque la forma no coincide con el
 * tipo de la cuenta (Fudo pone la caja del local también a débito y
 * transferencia). No suman en ningún saldo hasta que se corrijan.
 */
function AvisoSinCuenta({ pagos }: { pagos: PagoSinCuenta[] }) {
  const [abierto, setAbierto] = useState(false)
  if (pagos.length === 0) return null
  const total = pagos.reduce((s, p) => s + p.monto, 0)
  return (
    <div className="space-y-3 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm text-warning">
      <div className="flex flex-wrap items-center gap-x-3 gap-y-1">
        <IconAlertTriangle size={16} className="shrink-0" aria-hidden />
        <span className="min-w-48 flex-1 font-medium">
          {pagos.length === 1 ? '1 pago no descuenta' : `${pagos.length} pagos no descuentan`} de ninguna cuenta ({formatearMonedaExacta(total)}):
          la forma de pago no coincide con la cuenta.
        </span>
        <button
          type="button"
          onClick={() => setAbierto(a => !a)}
          aria-expanded={abierto}
          className="presionable inline-flex min-h-11 items-center font-semibold underline decoration-2 underline-offset-4"
        >
          {abierto ? 'Ocultar' : 'Ver cuáles'}
        </button>
      </div>
      {abierto && (
        <>
          <p className="text-text">
            Por ejemplo, un pago con débito que Fudo cargó en la caja del local. Si salió de otra cuenta, anulá el pago en el gasto y
            registralo con la cuenta correcta; si no, corregí el saldo con un ajuste.
          </p>
          <ul className="divide-y divide-border overflow-hidden rounded-lg border border-border bg-surface text-text">
            {pagos.map(p => (
              <li key={p.pago_id} className="flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2">
                <div className="min-w-0 flex-1 basis-56">
                  <p className="font-medium">{p.proveedor} · {formatearMonedaExacta(p.monto)}</p>
                  <p className="text-xs text-muted">{formatearFecha(p.fecha)} · {p.local} · {p.motivo}</p>
                </div>
                <Link href={`/admin/gastos?gasto=${p.gasto_id}`} className="presionable inline-flex min-h-11 items-center text-xs font-semibold underline underline-offset-4">
                  Abrir el gasto
                </Link>
              </li>
            ))}
          </ul>
        </>
      )}
    </div>
  )
}

function EtiquetaSinSaldo({ className }: { className: string }) {
  return (
    <span className={`rounded-full border border-warning bg-warning-bg px-2.5 py-1 text-xs font-semibold text-warning ${className}`}>
      Cargá el saldo inicial
    </span>
  )
}

// ---------------------------------------------------------------------------- detalle

function Detalle({ cuenta, acciones, mes, mesHoy, lineas, errorLineas, gestiona, sinCuenta }: {
  cuenta: CuentaResumen | null
  acciones: React.ReactNode
  mes: string
  mesHoy: string
  lineas: LineaCuenta[] | null
  errorLineas: string | null
  gestiona: boolean
  sinCuenta: PagoSinCuenta[]
}) {
  const [filtro, setFiltro] = useState<'todos' | LineaCuenta['tipo']>('todos')
  const [anulando, setAnulando] = useState<LineaCuenta | null>(null)

  const volver = (
    <Link href="/admin/tesoreria/cuentas" className="presionable inline-flex min-h-11 items-center gap-1.5 text-sm font-semibold text-muted hover:text-text">
      <IconArrowLeft size={16} aria-hidden /> Todas las cuentas
    </Link>
  )
  if (!cuenta) {
    return (
      <>
        {volver}
        <EmptyState icono={IconBuildingBank} titulo="No encontramos esa cuenta" descripcion="Puede que la hayan desactivado. Volvé a la lista." />
      </>
    )
  }

  const tipos = ['todos', ...new Set((lineas ?? []).map(l => l.tipo))] as ('todos' | LineaCuenta['tipo'])[]
  const visibles = (lineas ?? []).filter(l => filtro === 'todos' || l.tipo === filtro).slice().reverse()
  const extra = extraDe(cuenta)
  const href = (m: string) => `/admin/tesoreria/cuentas?cuenta=${cuenta.id}&mes=${m}`
  const anterior = sumarMes(mes, -1)
  const siguiente = sumarMes(mes, 1)
  const hayAnterior = cuenta.saldo_inicial_fecha == null || anterior >= cuenta.saldo_inicial_fecha.slice(0, 7)

  return (
    <>
      {volver}
      <PageHeader
        icono={ICONO_TIPO[cuenta.tipo] ?? IconWallet}
        titulo={cuenta.nombre}
        descripcion={[tipoCuenta(cuenta.tipo), cuenta.unidad, extra].filter(Boolean).join(' · ')}
        acciones={acciones}
      />

      {cuenta.saldo_inicial == null ? (
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning">
          <IconAlertTriangle size={16} className="shrink-0" aria-hidden />
          <span className="min-w-48 flex-1">Esta cuenta no tiene saldo inicial: sin él no se puede saber cuánto hay. Cargalo con la fecha del conteo.</span>
          <Link href="/admin/cajas" className="presionable inline-flex min-h-11 items-center font-semibold underline decoration-2 underline-offset-4">
            Ir a Parámetros › Cuentas
          </Link>
        </div>
      ) : (
        <div className="max-w-md">
          <KpiCard
            icon={<IconWallet size={18} aria-hidden />}
            label={cuenta.tipo === 'tarjeta' ? 'A pagar hoy' : 'Saldo de hoy'}
            value={formatearMonedaExacta(cuenta.tipo === 'tarjeta' ? -(cuenta.saldo ?? 0) : cuenta.saldo ?? 0)}
            detalle={`inicial ${formatearMonedaExacta(cuenta.saldo_inicial)} · ${fechaCorta(cuenta.saldo_inicial_fecha!)}`}
          />
        </div>
      )}

      <AvisoSinCuenta pagos={sinCuenta} />

      {cuenta.saldo_inicial != null && (
        <section aria-label="Movimientos" className="space-y-3">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <ChipGroup
              opciones={tipos.map(t => ({ value: t, label: t === 'todos' ? 'Todos' : TIPOS_LINEA[t] }))}
              value={tipos.includes(filtro) ? filtro : 'todos'}
              onChange={setFiltro}
            />
            <nav aria-label="Mes" className="flex items-center gap-1">
              <FlechaMes href={hayAnterior ? href(anterior) : null} etiqueta="Mes anterior" ayuda="No hay movimientos antes del saldo inicial"><IconChevronLeft size={18} aria-hidden /></FlechaMes>
              <span className="min-w-36 text-center text-sm font-semibold text-text">{nombreMes(mes)}</span>
              <FlechaMes href={siguiente <= mesHoy ? href(siguiente) : null} etiqueta="Mes siguiente" ayuda="Es el mes en curso"><IconChevronRight size={18} aria-hidden /></FlechaMes>
            </nav>
          </div>

          {errorLineas && <p role="alert" className="text-sm text-brand-red">{errorLineas}</p>}
          {lineas && (visibles.length === 0 ? (
            <p className="rounded-xl border border-border bg-surface px-4 py-6 text-center text-sm text-muted">
              Sin movimientos {filtro === 'todos' ? 'en este mes' : 'con este filtro'}.
            </p>
          ) : (
            <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
              {visibles.map(l => (
                <FilaLinea
                  key={`${l.documento}-${l.documento_id}-${l.importe > 0 ? 'e' : 's'}`}
                  l={l}
                  esTarjeta={cuenta.tipo === 'tarjeta'}
                  onAnular={gestiona && !l.anulado && (l.documento === 'movimientos_cuentas' || l.documento === 'ajustes_saldo') ? () => setAnulando(l) : undefined}
                />
              ))}
            </ul>
          ))}
        </section>
      )}

      <ModalAnular linea={anulando} onClose={() => setAnulando(null)} />
    </>
  )
}

function FlechaMes({ href, etiqueta, ayuda, children }: { href: string | null; etiqueta: string; ayuda: string; children: React.ReactNode }) {
  const clase = 'flex h-11 w-11 items-center justify-center rounded-xl border border-border'
  if (!href) {
    return <span role="link" aria-disabled="true" aria-label={`${etiqueta}: ${ayuda.toLowerCase()}`} title={ayuda} className={`${clase} text-faint opacity-40`}>{children}</span>
  }
  return <Link href={href} aria-label={etiqueta} className={`presionable ${clase} hover:bg-surface2`}>{children}</Link>
}

function FilaLinea({ l, esTarjeta, onAnular }: { l: LineaCuenta; esTarjeta: boolean; onAnular?: () => void }) {
  const entra = l.importe > 0
  return (
    <li className={`flex flex-wrap items-center gap-x-3 gap-y-1 px-4 py-3 ${l.anulado ? 'opacity-60' : ''}`}>
      <div className="min-w-0 flex-1 basis-48">
        <p className={`text-sm font-medium text-text ${l.anulado ? 'line-through' : ''}`}>{l.descripcion}</p>
        <p className="text-xs text-muted">
          {formatearFecha(l.fecha)} · {TIPOS_LINEA[l.tipo]}
          {l.anulado && ` · Anulado${l.anulado_motivo ? `: ${l.anulado_motivo}` : ''}`}
        </p>
      </div>
      <div className="ml-auto flex items-center gap-3">
        <div className="text-right">
          <p className={`text-sm font-semibold tabular-nums ${l.anulado ? 'text-muted line-through' : entra ? 'text-success' : 'text-text'}`}>
            {entra ? '+' : '−'}{formatearMonedaExacta(Math.abs(l.importe))}
          </p>
          {l.acumulado != null && (
            <p className="text-xs text-muted tabular-nums">
              {esTarjeta ? 'debe' : 'queda'} {formatearMonedaExacta(esTarjeta ? -l.acumulado : l.acumulado)}
            </p>
          )}
        </div>
        {onAnular && (
          <button
            type="button"
            onClick={onAnular}
            className="presionable min-h-11 rounded-xl border border-border px-3 text-xs font-semibold text-muted hover:bg-surface2 hover:text-text"
          >
            Anular
          </button>
        )}
      </div>
    </li>
  )
}

function ModalAnular({ linea, onClose }: { linea: LineaCuenta | null; onClose: () => void }) {
  const toast = useToast()
  const [motivo, setMotivo] = useState('')
  const [pendiente, startTransition] = useTransition()
  const es = linea?.documento === 'ajustes_saldo' ? 'ajuste' : 'movimiento'

  function cerrar() {
    setMotivo('')
    onClose()
  }
  function anular() {
    if (!linea) return
    if (!motivo.trim()) { toast.error('Escribí el motivo de la anulación.'); return }
    startTransition(async () => {
      const r = await anularDocumento(linea.documento as 'movimientos_cuentas' | 'ajustes_saldo', linea.documento_id, motivo)
      if (!r.ok) { toast.error(r.error); return }
      toast.success(es === 'ajuste' ? 'Ajuste anulado' : 'Movimiento anulado')
      cerrar()
    })
  }

  return (
    <Modal open={!!linea} onClose={cerrar} title={`Anular ${es}`} accent="red">
      {linea && (
        <div className="space-y-4">
          <p className="text-sm text-muted">
            <span className="font-medium text-text">{linea.descripcion}</span> · {formatearFecha(linea.fecha)} · {formatearMonedaExacta(Math.abs(linea.importe))}.
            {' '}Deja de sumar en el saldo, pero se sigue viendo tachado.
          </p>
          <label className="block">
            <span className="mb-1.5 block text-xs font-semibold uppercase tracking-wider text-accent-fg">Motivo (obligatorio)</span>
            <input className={controlClass} value={motivo} onChange={e => setMotivo(e.target.value)} maxLength={300} autoFocus />
          </label>
          <div className="flex gap-2">
            <button type="button" onClick={cerrar} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2">
              Cancelar
            </button>
            <button type="button" onClick={anular} disabled={pendiente} className="presionable min-h-11 flex-1 rounded-xl bg-red-600 text-sm font-bold text-white hover:bg-red-500 disabled:opacity-40">
              {pendiente ? 'Anulando…' : 'Anular'}
            </button>
          </div>
        </div>
      )}
    </Modal>
  )
}

// ---------------------------------------------------------------------------- cobros de Fudo (G7)

/**
 * Trae los cobros de los locales con Fudo: al abrir (solo los que no se
 * trajeron en 10 minutos) y con «Actualizar». Si entró algo, recarga los
 * saldos. Avisa de los medios sin cuenta (lo cobrado con ellos no suma).
 */
function CobrosFudo({ estado }: { estado: CobrosFudoEstado }) {
  const router = useRouter()
  const toast = useToast()
  const [trayendo, setTrayendo] = useState(false)
  const [activo, setActivo] = useState(true)
  const abierto = useRef(false)

  async function traer(alAbrir: boolean) {
    setTrayendo(true)
    try {
      const r = await fetch('/api/tesoreria/fudo-cobros', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ alAbrir }) })
      const d = await r.json().catch(() => ({})) as { activo?: boolean; locales?: { local: string; ok: boolean; omitido?: boolean; error?: string }[]; error?: string }
      if (!r.ok) { if (!alAbrir) toast.error(d.error ?? 'No pudimos traer los cobros de Fudo.'); return }
      if (d.activo === false) { setActivo(false); return }
      const traidos = (d.locales ?? []).filter(l => l.ok && !l.omitido)
      const fallas = (d.locales ?? []).filter(l => !l.ok)
      if (traidos.length || fallas.length) router.refresh()
      if (!alAbrir) {
        if (fallas.length) toast.error(`No se trajeron los cobros de ${fallas.map(f => f.local).join(', ')}. Probá de nuevo en un rato.`)
        else toast.success(traidos.length ? `Cobros de Fudo al día (${traidos.length === 1 ? '1 local' : `${traidos.length} locales`})` : 'Los cobros de Fudo ya estaban al día')
      }
    } catch {
      if (!alAbrir) toast.error('No pudimos traer los cobros de Fudo. Probá de nuevo en un rato.')
    } finally {
      setTrayendo(false)
    }
  }

  useEffect(() => {
    if (abierto.current) return
    abierto.current = true
    void traer(true)
  }, []) // eslint-disable-line react-hooks/exhaustive-deps

  if (!activo && estado.sinMapear.length === 0 && !estado.mesCerrado) return null
  const total = estado.sinMapear.reduce((s, m) => s + m.importe, 0)
  return (
    <div className="space-y-3">
      {activo && (
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-sm text-muted">
          <span className="min-w-48 flex-1">
            Cobros de los locales con Fudo: {trayendo ? 'trayendo…' : estado.ultimaOk ? `traídos ${formatearFechaHora(estado.ultimaOk)}` : 'todavía sin traer'}
            {estado.conError.length > 0 && <span className="text-warning"> · falló {estado.conError.join(', ')}</span>}
          </span>
          <button type="button" onClick={() => void traer(false)} disabled={trayendo}
            className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl border border-border px-3 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50">
            <IconRefresh size={16} className={trayendo ? 'animate-spin' : ''} aria-hidden /> Actualizar
          </button>
        </div>
      )}
      {estado.mesCerrado && <AvisoCobrosMesCerrado aviso={estado.mesCerrado} />}
      {estado.sinMapear.length > 0 && (
        <div className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-xl border border-warning bg-warning-bg px-4 py-2 text-sm font-medium text-warning">
          <IconAlertTriangle size={16} className="shrink-0" aria-hidden />
          <span className="min-w-48 flex-1">
            {estado.sinMapear.length === 1 ? '1 medio de pago no tiene cuenta' : `${estado.sinMapear.length} medios de pago no tienen cuenta`}
            {total > 0 ? ` (${formatearMonedaExacta(total)} en 60 días)` : ''}: lo cobrado con {estado.sinMapear.length === 1 ? 'él' : 'ellos'} no suma.
          </span>
          <Link href="/admin/medios-fudo" className="presionable inline-flex min-h-11 items-center font-semibold underline decoration-2 underline-offset-4">
            Elegir la cuenta en Parámetros › Medios de pago
          </Link>
        </div>
      )}
    </div>
  )
}

/** G9: Fudo trajo cobros que cambian un mes cerrado. Se guardan igual (es un dato externo); se avisa para revisar los saldos. */
function AvisoCobrosMesCerrado({ aviso }: { aviso: NonNullable<CobrosFudoEstado['mesCerrado']> }) {
  const toast = useToast()
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const [pendiente, startTransition] = useTransition()
  const meses = aviso.meses.map(nombrePeriodo).join(', ')
  function visto() {
    startTransition(async () => {
      const r = await avisoCobrosMesCerradoVisto(aviso.ids)
      if (!r.ok) toast.error(r.error)
    })
  }
  return (
    <div role="status" className="flex flex-wrap items-center gap-x-3 gap-y-1 rounded-xl border border-warning bg-warning-bg px-4 py-2 text-sm font-medium text-warning">
      <IconLock size={16} className="shrink-0" aria-hidden />
      <span className="min-w-48 flex-1">
        Se importaron cobros de un mes cerrado ({meses}) en {aviso.locales.join(', ')}. Se guardaron igual porque vienen de Fudo: revisá los saldos de esas cuentas en ese mes.
      </span>
      {gestiona && (
        <button type="button" onClick={visto} disabled={pendiente}
          className="presionable inline-flex min-h-11 items-center font-semibold underline decoration-2 underline-offset-4 disabled:opacity-50">
          {pendiente ? 'Guardando…' : 'Entendido'}
        </button>
      )}
    </div>
  )
}
