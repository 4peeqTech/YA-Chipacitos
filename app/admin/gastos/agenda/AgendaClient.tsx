'use client'

import { useState } from 'react'
import Link from 'next/link'
import { IconAlertTriangle, IconCalendarDue, IconCash, IconRefresh, IconReceiptRefund, IconWallet } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import KpiCard from '@/components/ui/KpiCard'
import EmptyState from '@/components/ui/EmptyState'
import SearchInput from '@/components/ui/SearchInput'
import ClearFiltersButton from '@/components/ui/ClearFiltersButton'
import { Puntos } from '@/components/ui/Cargando'
import { controlClass } from '@/components/ui/Field'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { puede } from '@/lib/permisos/acceso'
import { ACCIONES } from '@/lib/permisos/catalogo'
import { useToast } from '@/components/ui/ProveedorUI'
import { useRevisarPantalla } from '@/components/ui/useRevisarPantalla'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { sumarDias } from '@/lib/fechas'
import { aPagarAgenda, alternarVencimiento, claveVencimiento as clave, deudoresDeAgenda, filasDeProveedor, mismoProveedorPorGasto, totalAPagar, type AgendaFila, type CuentaPago, type Deudor, type FormaPago } from '@/lib/gastos/pagos'
import { useActualizarFudo } from '../useActualizarFudo'
import type { EstadoFudo } from '../GastosClient'
import RegistrarPago, { type ItemAPagar } from '../RegistrarPago'
import ElegirProveedor from './ElegirProveedor'
import ResumenesTarjeta, { type CuentaOrigen, type ResumenTarjeta } from './ResumenesTarjeta'

const POR_GRUPO = 50
const sinTildes = (s: string) => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase()

/** Lo elegido, de a un gasto: suma los vencimientos elegidos y lleva todas sus cuotas con saldo, para sumar otra al pagar. */
function aItems(filas: AgendaFila[], todas: AgendaFila[]): ItemAPagar[] {
  const por = new Map<string, ItemAPagar>()
  for (const f of filas) {
    const it = por.get(f.gastoId)
    const saldo = Math.abs(f.importe)
    if (it) {
      it.saldo = Math.round((it.saldo + saldo) * 100) / 100
      if (f.vence < it.vence) it.vence = f.vence
    } else {
      por.set(f.gastoId, {
        gastoId: f.gastoId, esNc: f.esNc, saldo, vence: f.vence, fecha: f.fecha,
        titulo: f.titulo || f.proveedor, comprobante: f.comprobante, local: f.local, deFudo: f.origen === 'fudo',
      })
    }
  }
  return [...por.values()].map(it => {
    const cuotas = todas.filter(f => f.gastoId === it.gastoId).sort((a, b) => a.vence.localeCompare(b.vence) || a.nro - b.nro)
    if (it.esNc) return it
    const ultima = cuotas.findLastIndex(c => filas.some(f => clave(f) === clave(c)))
    return { ...it, cuotas: cuotas.map(c => ({ nro: c.nro, vence: c.vence, saldo: c.importe })), marcadas: ultima + 1 }
  })
}

export default function AgendaClient({ filas, error, hoy, cuentas, formas, fudo, resumenes, origenes }: {
  filas: AgendaFila[]
  error: string | null
  hoy: string
  cuentas: CuentaPago[]
  formas: FormaPago[]
  fudo: EstadoFudo
  resumenes: ResumenTarjeta[]
  origenes: CuentaOrigen[]
}) {
  const toast = useToast()
  const [revisando, revisar] = useRevisarPantalla()
  const acceso = useAcceso()
  const puedeCargar = !!acceso && (acceso.esAdmin || puede(acceso, ACCIONES.cargarGastos))
  const { actualizando, actualizar, respondieron } = useActualizarFudo(fudo.activo && puedeCargar, toast)
  const [proveedor, setProveedor] = useState('')
  const [local, setLocal] = useState('')
  const [forma, setForma] = useState('')
  const [busqueda, setBusqueda] = useState('')
  const [sel, setSel] = useState<Set<string>>(new Set())
  const [verMas, setVerMas] = useState<Record<string, number>>({})
  const [pagando, setPagando] = useState<{ items: ItemAPagar[]; proveedor: string; proveedorId: string | null; forma: string | null; cuentaId: string | null; porProveedor?: boolean; debe?: number } | null>(null)
  const [eligiendo, setEligiendo] = useState(false)

  const semana = sumarDias(hoy, 7)
  const proveedores = [...new Map(filas.map(f => [f.proveedorId ?? `sin:${f.proveedor}`, f.proveedor])).entries()].sort((a, b) => a[1].localeCompare(b[1]))
  const locales = [...new Set(filas.map(f => f.local))].sort()
  const formasUsadas = [...new Set(filas.map(f => f.formaPago).filter((x): x is string => !!x))].sort()
  const q = sinTildes(busqueda.trim())
  const visibles = filas.filter(f =>
    (!proveedor || (f.proveedorId ?? `sin:${f.proveedor}`) === proveedor)
    && (!local || f.local === local)
    && (!forma || f.formaPago === forma)
    && (!q || sinTildes(`${f.proveedor} ${f.titulo ?? ''} ${f.comprobante ?? ''}`).includes(q)))
  const hayFiltros = !!(proveedor || local || forma || busqueda)

  const deudas = filas.filter(f => !f.esNc)
  // Las NC restan solo de lo que se le debe a su proveedor (21-12).
  const { total, descontado } = aPagarAgenda(filas)
  const vencido = deudas.filter(f => f.vencido).reduce((s, f) => s + f.importe, 0)
  const aFavor = -filas.filter(f => f.esNc).reduce((s, f) => s + f.importe, 0)

  const grupos: [string, AgendaFila[]][] = [
    ['Vencido', visibles.filter(f => !f.esNc && f.vence < hoy)],
    ['Vence esta semana', visibles.filter(f => !f.esNc && f.vence >= hoy && f.vence <= semana)],
    ['Más adelante', visibles.filter(f => !f.esNc && f.vence > semana)],
    ['A favor (notas de crédito)', visibles.filter(f => f.esNc)],
  ]

  const elegidas = filas.filter(f => sel.has(clave(f)))
  const itemsSel = aItems(elegidas, filas)
  const provSel = mismoProveedorPorGasto(elegidas)
  const soloNc = elegidas.length > 0 && elegidas.every(f => f.esNc)
  const unGastoSinProv = elegidas.some(f => f.proveedorId == null) && new Set(elegidas.map(f => f.gastoId)).size > 1

  function alternar(f: AgendaFila) {
    setSel(s => alternarVencimiento(filas, s, f))
  }

  function pagarElegidos() {
    if (!provSel || soloNc) return
    const f0 = elegidas[0]
    setPagando({ items: itemsSel, proveedor: f0.proveedor, proveedorId: f0.proveedorId, forma: f0.formaPago, cuentaId: null, debe: debeA(f0.proveedorId) })
  }

  // R6: se elige a quién y cuánto; el pago se reparte solo, de lo que vence antes a lo que vence después.
  const deudores = deudoresDeAgenda(filas)
  /** Todo lo que se le debe a ese proveedor, no solo lo elegido. */
  const debeA = (id: string | null) => deudores.find(d => d.proveedorId === id)?.debe
  function pagarAProveedor(d: Deudor) {
    const suyas = filasDeProveedor(filas, d.proveedorId)
    const primera = suyas.filter(f => !f.esNc).sort((a, b) => a.vence.localeCompare(b.vence))[0]
    setEligiendo(false)
    setPagando({ items: aItems(suyas, suyas), proveedor: d.proveedor, proveedorId: d.proveedorId, forma: primera.formaPago, cuentaId: null, porProveedor: true, debe: d.debe })
  }

  function confirmarDebito(f: AgendaFila) {
    // El banco debitó esa cuota: se propone su importe, sin sumarle las anteriores (por eso va sin las cuotas).
    // La forma es la de débito automático (el gasto del mes pudo generarse con otra).
    const debito = formas.find(x => x.tipo === 'debito_automatico')?.nombre ?? f.formaPago
    const otrasCuotas = filas.filter(x => x.gastoId === f.gastoId && x.nro !== f.nro).reduce((s, x) => s + x.importe, 0)
    setPagando({ items: aItems([f], []).map(i => ({ ...i, otrasCuotas })), proveedor: f.proveedor, proveedorId: f.proveedorId, forma: debito, cuentaId: f.debitoCuentaId, debe: debeA(f.proveedorId) })
  }

  const vencimientosDe = new Map<string, number>()
  for (const f of filas) vencimientosDe.set(f.gastoId, (vencimientosDe.get(f.gastoId) ?? 0) + 1)

  const sinConexion = fudo.activo ? fudo.locales.filter(l => l.ultimoError && !respondieron.includes(l.local)) : []

  return (
    <div className="space-y-6 pb-28">
      <PageHeader
        icono={IconCalendarDue}
        titulo="Agenda de pagos"
        descripcion="Lo que hay que pagar, por vencimiento. Tildá los que vas a pagar, o elegí un proveedor y poné cuánto."
        acciones={
          <>
            <AyudaLink seccion="admin" ancla="gastos-agenda" />
            {deudores.length > 0 && (
              <button type="button" disabled={revisando}
                onClick={() => {
                  // Con el filtro de proveedor puesto ya se sabe a quién.
                  const d = deudores.find(x => x.proveedorId === proveedor)
                  if (d) pagarAProveedor(d)
                  else setEligiendo(true)
                }}
                className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-semibold text-black hover:opacity-90 disabled:opacity-50">
                <IconCash size={16} aria-hidden /> Pagar a un proveedor
              </button>
            )}
          </>
        }
      />

      <div className="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
        <KpiCard icon={<IconWallet size={18} aria-hidden />} label="A pagar" value={formatearMonedaExacta(total)}
          detalle={deudas.length
            ? `${deudas.length} ${deudas.length === 1 ? 'vencimiento' : 'vencimientos'}${descontado > 0 ? `, menos ${formatearMonedaExacta(descontado)} a favor` : ''}`
            : 'Todo al día'} tono={deudas.length ? 'peligro' : 'exito'} />
        <KpiCard icon={<IconAlertTriangle size={18} aria-hidden />} label="Vencido" value={formatearMonedaExacta(vencido)}
          detalle="con la fecha pasada" tono={vencido > 0 ? 'alerta' : 'neutro'} />
        <div className="sm:col-span-2 xl:col-span-1">
          <KpiCard icon={<IconReceiptRefund size={18} aria-hidden />} label="A favor" value={formatearMonedaExacta(aFavor)} detalle="notas de crédito sin usar" tono={aFavor > 0 ? 'exito' : 'neutro'} />
        </div>
      </div>

      <ResumenesTarjeta resumenes={resumenes} origenes={origenes} hoy={hoy} />

      <div className="space-y-3">
        <div className="flex flex-wrap items-center gap-3">
          <select aria-label="Filtrar por proveedor" value={proveedor} onChange={e => setProveedor(e.target.value)} className={`${controlClass} min-h-11 w-full sm:w-60`}>
            <option value="">Todos los proveedores</option>
            {proveedores.map(([id, n]) => <option key={id} value={id}>{n}</option>)}
          </select>
          <select aria-label="Filtrar por local" value={local} onChange={e => setLocal(e.target.value)} className={`${controlClass} min-h-11 w-full sm:w-48`}>
            <option value="">Todos los locales</option>
            {locales.map(l => <option key={l} value={l}>{l}</option>)}
          </select>
          <select aria-label="Filtrar por forma de pago" value={forma} onChange={e => setForma(e.target.value)} className={`${controlClass} min-h-11 w-full sm:w-48`}>
            <option value="">Todas las formas</option>
            {formasUsadas.map(x => <option key={x} value={x}>{x}</option>)}
          </select>
          <SearchInput value={busqueda} onChange={setBusqueda} placeholder="Buscar proveedor, cuenta o factura" className="w-full sm:w-72" />
          <ClearFiltersButton visible={hayFiltros} onClick={() => { setProveedor(''); setLocal(''); setForma(''); setBusqueda('') }} />
        </div>
        {fudo.activo && puedeCargar && (
          <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-sm text-muted">
            {sinConexion.length > 0 && (
              <span className="inline-flex items-center gap-1.5 text-warning">
                <IconAlertTriangle size={15} aria-hidden /> No se pudo actualizar con Fudo: {sinConexion.map(l => l.local.replace(/^YA! /, '')).join(', ')}.
              </span>
            )}
            <button type="button" onClick={() => actualizar(false)} disabled={actualizando}
              className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl px-2 font-semibold text-text hover:bg-surface2 disabled:opacity-60">
              {actualizando ? <><Puntos /> Actualizando con Fudo</> : <><IconRefresh size={15} aria-hidden /> Actualizar con Fudo</>}
            </button>
          </div>
        )}
      </div>

      {error && <p role="alert" className="text-sm text-brand-red">{error}</p>}
      {/* Después de un corte: lo que se ve puede ser viejo, no se paga hasta tener lo nuevo. */}
      {revisando && <p role="status" className="flex items-center gap-2 text-sm font-semibold text-text"><Puntos /> Actualizando la agenda</p>}

      {!error && visibles.length === 0 ? (
        <EmptyState icono={IconCash} titulo={hayFiltros ? 'Nada con estos filtros' : 'No hay nada para pagar'} descripcion={hayFiltros ? 'Probá sacar algún filtro.' : 'Todo lo cargado está pagado.'} />
      ) : (
        <div className={`space-y-5 ${revisando ? 'opacity-50' : ''}`} inert={revisando}>
          {grupos.filter(([, fs]) => fs.length).map(([titulo, fs]) => {
            const n = verMas[titulo] ?? POR_GRUPO
            return (
              <section key={titulo} aria-label={titulo} className="space-y-2">
                <h2 className="flex flex-wrap items-baseline justify-between gap-2 text-sm font-semibold text-muted">
                  <span>{titulo} · {fs.length}</span>
                  <span className="tabular-nums text-text">{formatearMonedaExacta(fs.reduce((s, f) => s + f.importe, 0))}</span>
                </h2>
                <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
                  {fs.slice(0, n).map(f => (
                    <FilaAgenda key={clave(f)} f={f} enCuotas={f.nro > 1 || (vencimientosDe.get(f.gastoId) ?? 0) > 1} hoy={hoy} elegida={sel.has(clave(f))} onElegir={() => alternar(f)} onConfirmarDebito={() => confirmarDebito(f)} />
                  ))}
                </ul>
                {fs.length > n && (
                  <button type="button" onClick={() => setVerMas(v => ({ ...v, [titulo]: n + POR_GRUPO }))}
                    className="presionable min-h-11 w-full rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2">
                    Ver {Math.min(POR_GRUPO, fs.length - n)} más (quedan {fs.length - n})
                  </button>
                )}
              </section>
            )
          })}
        </div>
      )}

      {elegidas.length > 0 && (
        <div className="fixed inset-x-0 bottom-[57px] z-30 border-t border-border bg-surface px-4 py-3 shadow-lg lg:bottom-0 lg:left-60 lg:group-data-[menu=angosto]/menu:left-16">
          <div className="mx-auto flex max-w-5xl flex-wrap items-center gap-3">
            <div className="min-w-0 basis-full text-sm sm:flex-1 sm:basis-56">
              <p className="font-semibold text-text">
                {elegidas.length} {elegidas.length === 1 ? 'elegido' : 'elegidos'} · {formatearMonedaExacta(totalAPagar(itemsSel))}
              </p>
              <p className={`text-xs ${!provSel || soloNc ? 'text-warning' : 'text-muted'}`}>
                {unGastoSinProv ? 'Un gasto sin proveedor se paga solo. Si viene de Fudo, vinculalo en Clasificar Fudo › Proveedores.'
                  : !provSel ? 'Un pago es de un solo proveedor: elegí vencimientos de uno solo.'
                  : soloNc ? 'Una nota de crédito sola no se paga: elegí también una factura.'
                  : itemsSel.some(i => (i.cuotas?.length ?? 0) > 1) ? `${elegidas[0].proveedor} · las cuotas se pagan de la más vieja a la más nueva`
                  : elegidas[0].proveedor}
              </p>
            </div>
            {/* En el celular, los dos botones van juntos debajo del total. */}
            <div className="flex w-full gap-3 sm:w-auto">
              <button type="button" onClick={() => setSel(new Set())} className="presionable min-h-11 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2">
                Limpiar
              </button>
              <button type="button" onClick={pagarElegidos} disabled={!provSel || soloNc}
                className="presionable min-h-11 flex-1 rounded-xl bg-accent px-5 text-sm font-semibold text-black hover:opacity-90 disabled:opacity-40 sm:flex-none">
                Pagar
              </button>
            </div>
          </div>
        </div>
      )}

      <ElegirProveedor open={eligiendo} deudores={deudores} haySinProveedor={deudas.some(f => !f.proveedorId)}
        onCerrar={() => setEligiendo(false)} onElegir={pagarAProveedor} />

      {pagando && (
        <RegistrarPago
          open
          porProveedor={pagando.porProveedor}
          proveedor={pagando.proveedor}
          proveedorId={pagando.proveedorId}
          items={pagando.items}
          cuentas={cuentas}
          formas={formas}
          formaInicial={pagando.forma}
          cuentaInicial={pagando.cuentaId}
          debe={pagando.debe}
          hoy={hoy}
          onCerrar={() => setPagando(null)}
          onListo={() => setSel(new Set())}
          onSinConfirmar={() => { setSel(new Set()); revisar() }}
        />
      )}
    </div>
  )
}

function FilaAgenda({ f, enCuotas, hoy, elegida, onElegir, onConfirmarDebito }: {
  f: AgendaFila
  /** El gasto está partido: se dice qué cuota es. */
  enCuotas: boolean
  hoy: string
  elegida: boolean
  onElegir: () => void
  onConfirmarDebito: () => void
}) {
  const vencida = !f.esNc && f.vence < hoy
  return (
    <li className={`flex flex-wrap items-center gap-x-3 gap-y-1 px-3 py-2 ${elegida ? 'bg-accent-bg' : ''}`}>
      <label className="flex min-h-11 min-w-0 flex-1 basis-56 cursor-pointer items-center gap-3">
        <input type="checkbox" checked={elegida} onChange={onElegir} className="h-5 w-5 shrink-0" aria-label={`Elegir ${f.proveedor} ${f.comprobante ?? ''} ${enCuotas ? `cuota ${f.nro} ` : ''}${formatearMonedaExacta(f.importe)}`} />
        <span className="min-w-0">
          <span className="block text-sm font-medium text-text">{f.proveedor}</span>
          <span className="block text-xs text-muted">
            {[f.comprobante, f.titulo].filter(Boolean).join(' · ')}{f.comprobante || f.titulo ? ' · ' : ''}{f.local}
            {enCuotas && ` · cuota ${f.nro}`}
            {!f.esNc && <> · {vencida ? 'venció' : 'vence'} el {formatearFecha(f.vence)}</>}
            {f.estado === 'Parcial' && <span className="text-warning"> · pagado en parte</span>}
            {f.origen === 'fudo' && ' · Fudo'}
          </span>
        </span>
      </label>
      <div className="ml-auto flex items-center gap-2">
        {f.debitoCuentaId && (
          <button type="button" onClick={onConfirmarDebito}
            className="presionable min-h-11 rounded-xl border border-border px-3 text-xs font-semibold text-text hover:bg-surface2"
            title={`Débito automático de ${f.debitoCuenta}`}>
            Confirmar débito
          </button>
        )}
        <div className="text-right">
          <p className={`text-sm font-semibold tabular-nums ${f.esNc ? 'text-success' : vencida ? 'text-warning' : 'text-text'}`}>
            {formatearMonedaExacta(Math.abs(f.importe))}
          </p>
          <p className="text-xs text-muted">
            {f.esNc ? 'a favor' : f.debitoCuentaId ? 'débito a confirmar' : vencida ? 'vencido' : ''}
          </p>
        </div>
        <Link href={`/admin/gastos?gasto=${f.gastoId}`} className="presionable min-h-11 inline-flex items-center px-1 text-xs font-semibold text-muted underline underline-offset-4 hover:text-text">
          Ver
        </Link>
      </div>
    </li>
  )
}
