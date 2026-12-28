'use client'

import { useEffect, useMemo, useRef, useState, useTransition } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import { IconAlertTriangle, IconCash, IconClockHour4, IconPlus, IconRefresh, IconUsers, IconWallet, IconX } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import KpiCard from '@/components/ui/KpiCard'
import EmptyState from '@/components/ui/EmptyState'
import SearchInput from '@/components/ui/SearchInput'
import DataTable, { type Columna } from '@/components/ui/DataTable'
import Modal from '@/components/ui/Modal'
import { ChipGroup } from '@/components/ui/Chip'
import { Puntos } from '@/components/ui/Cargando'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { puede } from '@/lib/permisos/acceso'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { UNIDAD_MAYORISTA, aplicacionesCobro, comprobanteTexto, propuestaInicial, type FacturaPendiente } from '@/lib/gastos/cuentaCorriente'
import { aplicarCobro, guardarLocalCliente, quitarAplicacion } from '../acciones'
import type { CatalogosCobro } from '../cobros/CobrosClient'
import ModalCobro from '../cobros/ModalCobro'
import SeleccionFacturas from './SeleccionFacturas'

export interface ClienteCC {
  id: string
  nombre: string
  cuit: string | null
  codigo: string | null
  credito: boolean
  limite_credito: number | null
  es_sucursal: boolean
  activo: boolean
  de_posberry: boolean
  pendiente: number
  a_cuenta: number
  saldo: number
  d0_15: number
  d16_30: number
  d31_60: number
  d61: number
  facturas_pendientes: number
  mas_vieja: string | null
  ultima_factura: string | null
  ultimo_cobro: string | null
  con_aviso: number
}

interface Comprobante {
  id: string
  tipo: string
  punto_venta: number | null
  numero: number | null
  fecha: string
  total: number
  pendiente: number
  contado: boolean
  anulada: boolean
  aviso: string | null
  cobradoPosberry: number
  aplicado: number
}

interface CobroFicha {
  id: string
  fecha: string
  forma: string
  importe: number
  concepto: string | null
  anulado: boolean
  aplicaciones: { id: string; monto: number; comprobante: { tipo: string; punto_venta: number | null; numero: number | null } | null }[]
}

export interface FichaCliente {
  clienteId: string
  /** T10: el local de un cliente «Suc. …» (para la liquidación). */
  local: string | null
  pendientes: (FacturaPendiente & { aviso: string | null })[]
  comprobantes: Comprobante[]
  cobros: CobroFicha[]
  error: string | null
}

type Filtro = 'saldo' | 'todos' | 'sucursales'

const n = (v: number | null | undefined) => Number(v ?? 0)
const boton = 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl px-4 text-sm font-semibold'

function haceCuanto(iso: string | null): string {
  if (!iso) return 'nunca'
  const min = Math.round((Date.now() - new Date(iso).getTime()) / 60_000)
  if (min < 1) return 'recién'
  if (min < 60) return `hace ${min} min`
  const h = Math.round(min / 60)
  if (h < 24) return `hace ${h} h`
  return `hace ${Math.round(h / 24)} días`
}

export default function ClientesClient({ clientes, errorCarga, posberry, ficha, catalogos, hoy }: {
  clientes: ClienteCC[]
  errorCarga: string | null
  posberry: { ultimaOk: string | null; error: string | null }
  ficha: FichaCliente | null
  catalogos: CatalogosCobro
  hoy: string
}) {
  const router = useRouter()
  const toast = useToast()
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const [busqueda, setBusqueda] = useState('')
  const [filtro, setFiltro] = useState<Filtro>('saldo')
  const [importando, setImportando] = useState(false)
  const yaImporto = useRef(false)

  async function importar(alAbrir: boolean) {
    setImportando(true)
    try {
      const res = await fetch('/api/tesoreria/posberry', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ alAbrir }) })
      const j = await res.json().catch(() => ({})) as { salteado?: boolean; clientes?: number; ventas?: number; error?: string }
      if (!res.ok) { if (!alAbrir) toast.error(j.error ?? 'No pudimos traer las ventas de Posberry.'); return }
      if (!j.salteado) router.refresh()
      if (!alAbrir) toast.success(j.ventas ? `Listo: se revisaron ${j.ventas} comprobantes de Posberry` : 'Listo: no había nada nuevo en Posberry')
    } catch {
      if (!alAbrir) toast.error('No pudimos traer las ventas de Posberry.')
    } finally {
      setImportando(false)
    }
  }

  useEffect(() => {
    if (yaImporto.current) return
    yaImporto.current = true
    void importar(true)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const base = clientes.filter(c => !c.es_sucursal)
  const visibles = useMemo(() => {
    const q = busqueda.trim().toLowerCase()
    return clientes
      .filter(c => filtro === 'sucursales' ? c.es_sucursal : !c.es_sucursal)
      .filter(c => filtro !== 'saldo' || Math.abs(n(c.saldo)) >= 0.01 || n(c.a_cuenta) >= 0.01)
      .filter(c => !q || c.nombre.toLowerCase().includes(q) || (c.cuit ?? '').replace(/\D/g, '').includes(q.replace(/\D/g, '') || '§') || (c.codigo ?? '') === q)
      .sort((a, b) => filtro === 'todos' ? a.nombre.localeCompare(b.nombre) : n(b.saldo) - n(a.saldo))
  }, [clientes, busqueda, filtro])

  const aCobrar = base.reduce((s, c) => s + Math.max(n(c.saldo), 0), 0)
  const viejo = base.reduce((s, c) => s + Math.max(n(c.d31_60) + n(c.d61), 0), 0)
  const aCuenta = base.reduce((s, c) => s + n(c.a_cuenta), 0)
  const conSaldo = base.filter(c => n(c.saldo) >= 0.01).length
  const clienteFicha = ficha ? clientes.find(c => c.id === ficha.clienteId) ?? null : null

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconUsers}
        titulo="Clientes"
        descripcion="Cuánto debe cada cliente y desde cuándo. Las facturas vienen solas de Posberry; los cobros se registran acá."
        acciones={
          <>
            <AyudaLink seccion="admin" ancla="tesoreria-clientes" />
            <button type="button" onClick={() => importar(false)} disabled={importando}
              className={`${boton} border border-border text-text hover:bg-surface2 disabled:opacity-50`}>
              {importando ? <Puntos /> : <IconRefresh size={16} aria-hidden />} Actualizar
            </button>
          </>
        }
      />

      <p className="text-sm text-muted" aria-live="polite">
        {importando ? 'Trayendo lo nuevo de Posberry…' : `Posberry: actualizado ${haceCuanto(posberry.ultimaOk)}.`}
        {!importando && posberry.error && <span className="text-brand-red"> La última vez falló: {posberry.error}</span>}
      </p>

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      <div className="grid gap-3 sm:grid-cols-3">
        <KpiCard icon={<IconWallet size={18} aria-hidden />} label="A cobrar" value={formatearMonedaExacta(aCobrar)} detalle={`${conSaldo} ${conSaldo === 1 ? 'cliente' : 'clientes'} con saldo`} />
        <KpiCard icon={<IconClockHour4 size={18} aria-hidden />} label="De más de 30 días" value={formatearMonedaExacta(viejo)} detalle="facturas viejas sin cobrar" tono={viejo > 0 ? 'alerta' : 'neutro'} />
        <KpiCard icon={<IconCash size={18} aria-hidden />} label="A cuenta" value={formatearMonedaExacta(aCuenta)} detalle="cobrado sin aplicar" />
      </div>

      <div className="grid gap-3 sm:grid-cols-[1fr_auto] sm:items-center">
        <SearchInput value={busqueda} onChange={setBusqueda} placeholder="Buscar por nombre, CUIT o código" />
        <ChipGroup value={filtro} onChange={v => setFiltro(v as Filtro)}
          opciones={[{ value: 'saldo', label: 'Con saldo' }, { value: 'todos', label: 'Todos' }, { value: 'sucursales', label: 'Sucursales' }]} />
      </div>

      {visibles.length === 0 ? (
        <EmptyState icono={IconUsers}
          titulo={clientes.length === 0 ? 'Todavía no hay clientes' : busqueda ? 'No hay clientes con esa búsqueda' : 'Ningún cliente debe nada'}
          descripcion={clientes.length === 0 ? 'Se traen solos de Posberry: tocá «Actualizar».' : undefined} />
      ) : (
        // Al cambiar el filtro se vuelve al orden de ese filtro (el que se eligió tocando una columna se olvida).
        <ListaClientes key={filtro} clientes={visibles} onAbrir={id => router.push(`/admin/tesoreria/clientes?cliente=${id}`, { scroll: false })} />
      )}

      {filtro === 'sucursales' && (
        <p className="text-xs text-muted">Acá se ve lo que la fábrica les facturó a las sucursales en Posberry. En la ficha de cada una elegís su local: la Liquidación semanal compara esas facturas con lo que el local cargó en Fudo.</p>
      )}

      {ficha && (
        <Ficha ficha={ficha} cliente={clienteFicha} gestiona={gestiona} catalogos={catalogos} hoy={hoy}
          onCerrar={() => router.push('/admin/tesoreria/clientes', { scroll: false })} />
      )}
    </div>
  )
}

const TRAMOS: { titulo: string; de: (c: ClienteCC) => number; viejo: boolean }[] = [
  { titulo: '0 a 15', de: c => n(c.d0_15), viejo: false },
  { titulo: '16 a 30', de: c => n(c.d16_30), viejo: false },
  { titulo: '31 a 60', de: c => n(c.d31_60), viejo: true },
  { titulo: 'Más de 60', de: c => n(c.d61), viejo: true },
]
const hay = (v: number) => Math.abs(v) >= 0.01

function DatosCliente({ c }: { c: ClienteCC }) {
  return (
    <>
      <p className="break-words font-semibold text-text">
        {c.nombre}
        {c.con_aviso > 0 && <span className="ml-2 inline-flex items-center gap-1 rounded-lg bg-danger-bg px-2 py-0.5 align-middle text-xs font-normal text-danger"><IconAlertTriangle size={13} aria-hidden /> revisar</span>}
      </p>
      <p className="text-xs text-muted">
        {[c.cuit, c.codigo ? `código ${c.codigo}` : null, c.ultima_factura ? `última factura ${formatearFecha(c.ultima_factura)}` : null, c.ultimo_cobro ? `último cobro ${formatearFecha(c.ultimo_cobro)}` : null].filter(Boolean).join(' · ') || 'Sin movimientos'}
      </p>
    </>
  )
}

function SaldoCliente({ c }: { c: ClienteCC }) {
  const saldo = n(c.saldo)
  return (
    <>
      <p className={`whitespace-nowrap font-semibold tabular-nums ${saldo < 0 ? 'text-success' : 'text-text'}`}>{formatearMonedaExacta(saldo)}</p>
      {c.limite_credito != null && saldo > n(c.limite_credito)
        ? <p className="text-xs font-medium text-danger">pasó el límite de {formatearMonedaExacta(n(c.limite_credito))}</p>
        : saldo < 0 ? <p className="text-xs text-muted">a favor del cliente</p> : null}
    </>
  )
}

/** 23-12 (Ceci): cuánto debe cada uno y desde cuándo, en columnas. En el celular, una tarjeta por cliente. */
function ListaClientes({ clientes, onAbrir }: { clientes: ClienteCC[]; onAbrir: (id: string) => void }) {
  const total = (de: (c: ClienteCC) => number) => <span className="whitespace-nowrap tabular-nums text-text">{formatearMonedaExacta(clientes.reduce((s, c) => s + de(c), 0))}</span>
  const importe = (v: number, clase: string) => hay(v)
    ? <span className={`whitespace-nowrap tabular-nums ${clase}`}>{formatearMonedaExacta(v)}</span>
    : <span className="text-muted" aria-label="nada">–</span>
  const columnas: Columna<ClienteCC>[] = [
    { key: 'cliente', header: 'Cliente', render: c => <DatosCliente c={c} />, ordenar: c => c.nombre.toLowerCase(), pie: `${clientes.length} ${clientes.length === 1 ? 'cliente' : 'clientes'}`, className: 'min-w-52' },
    ...TRAMOS.map((t): Columna<ClienteCC> => ({
      key: t.titulo, header: <span className="whitespace-nowrap">{t.titulo} días</span>, alinear: 'right',
      render: c => importe(t.de(c), t.viejo ? 'font-medium text-warning' : 'text-text'), ordenar: t.de, pie: total(t.de),
    })),
    { key: 'a_cuenta', header: <span className="whitespace-nowrap">A cuenta</span>, alinear: 'right', render: c => importe(n(c.a_cuenta), 'text-info'), ordenar: c => n(c.a_cuenta), pie: total(c => n(c.a_cuenta)) },
    { key: 'saldo', header: 'Saldo', alinear: 'right', render: c => <SaldoCliente c={c} />, ordenar: c => n(c.saldo), pie: total(c => n(c.saldo)) },
  ]
  return (
    // La tabla va recién cuando entra entera: depende del ancho que deja el menú lateral, no del de la pantalla.
    <div className="@container">
      <div className="hidden @min-[985px]:block">
        <DataTable filas={clientes} columnas={columnas} filaKey={c => c.id} onFilaClick={c => onAbrir(c.id)} />
      </div>
      <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface @min-[985px]:hidden">
        {clientes.map(c => (
          <li key={c.id}>
            <Link href={`/admin/tesoreria/clientes?cliente=${c.id}`} scroll={false} className="block space-y-2 px-4 py-3 hover:bg-surface2">
              <div className="flex items-start justify-between gap-3">
                <div className="min-w-0 flex-1"><DatosCliente c={c} /></div>
                <div className="max-w-[45%] text-right"><SaldoCliente c={c} /></div>
              </div>
              {(TRAMOS.some(t => hay(t.de(c))) || hay(n(c.a_cuenta))) && (
                <dl className="grid grid-cols-2 gap-x-4 gap-y-1 text-xs sm:grid-cols-3">
                  {TRAMOS.filter(t => hay(t.de(c))).map(t => (
                    <div key={t.titulo} className="flex flex-wrap justify-between gap-x-2">
                      <dt className="text-muted">{t.titulo} días</dt>
                      <dd className={`tabular-nums ${t.viejo ? 'font-medium text-warning' : 'text-text'}`}>{formatearMonedaExacta(t.de(c))}</dd>
                    </div>
                  ))}
                  {hay(n(c.a_cuenta)) && (
                    <div className="flex flex-wrap justify-between gap-x-2">
                      <dt className="text-muted">A cuenta</dt>
                      <dd className="tabular-nums text-info">{formatearMonedaExacta(n(c.a_cuenta))}</dd>
                    </div>
                  )}
                </dl>
              )}
            </Link>
          </li>
        ))}
      </ul>
    </div>
  )
}

function Ficha({ ficha, cliente, gestiona, catalogos, hoy, onCerrar }: {
  ficha: FichaCliente
  cliente: ClienteCC | null
  gestiona: boolean
  catalogos: CatalogosCobro
  hoy: string
  onCerrar: () => void
}) {
  const [cobrar, setCobrar] = useState(false)
  const [aplicar, setAplicar] = useState<CobroFicha | null>(null)
  const [quitando, startQuitar] = useTransition()
  const toast = useToast()
  const disponibles = ficha.cobros
    .filter(c => !c.anulado)
    .map(c => ({ ...c, libre: Math.round((c.importe - c.aplicaciones.reduce((s, a) => s + a.monto, 0)) * 100) / 100 }))
    .filter(c => c.libre >= 0.01)

  function quitar(id: string) {
    startQuitar(async () => {
      const r = await quitarAplicacion(id)
      if (!r.ok) toast.error(r.error)
      else toast.success('Listo: lo aplicado volvió a quedar a cuenta')
    })
  }

  const titulo = cliente?.nombre ?? 'Cliente'
  return (
    <>
      <Modal open={!cobrar && !aplicar} onClose={onCerrar} title={titulo} size="xl" pantallaCompletaMobile>
        <div className="space-y-6">
          {ficha.error && <p role="alert" className="text-sm text-brand-red">{ficha.error}</p>}
          {cliente && (
            <div className="grid gap-3 sm:grid-cols-3">
              <Dato titulo="Saldo" valor={formatearMonedaExacta(n(cliente.saldo))} destacado />
              <Dato titulo="A cuenta" valor={formatearMonedaExacta(n(cliente.a_cuenta))} />
              <Dato titulo="Límite de crédito" valor={cliente.limite_credito != null ? formatearMonedaExacta(n(cliente.limite_credito)) : 'Sin límite'} />
            </div>
          )}

          {cliente?.es_sucursal && (
            <LocalVinculado clienteId={ficha.clienteId} local={ficha.local} locales={catalogos.unidades} gestiona={gestiona} />
          )}

          {gestiona && (
            <div className="flex flex-wrap gap-2">
              <button type="button" onClick={() => setCobrar(true)} className={`${boton} bg-accent text-black hover:opacity-90`}>
                <IconPlus size={16} aria-hidden /> Registrar cobro
              </button>
              {disponibles.length > 0 && ficha.pendientes.some(p => p.pendiente > 0) && (
                <button type="button" onClick={() => setAplicar(disponibles[0])} className={`${boton} border border-border text-text hover:bg-surface2`}>
                  Aplicar lo que está a cuenta
                </button>
              )}
            </div>
          )}

          <section className="space-y-2">
            <h3 className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Lo que debe</h3>
            {ficha.pendientes.length === 0 ? (
              <p className="text-sm text-muted">No tiene facturas pendientes.</p>
            ) : (
              <ul className="divide-y divide-border rounded-xl border border-border">
                {ficha.pendientes.map(f => (
                  <li key={f.id} className="flex items-center gap-3 px-3 py-2.5">
                    <div className="min-w-0 flex-1">
                      <p className="break-words text-sm font-medium text-text">{comprobanteTexto(f)}</p>
                      <p className="text-xs text-muted">{formatearFecha(f.fecha)}{f.pendiente > 0 ? ` · hace ${f.dias} días` : ' · a favor del cliente'}{f.pendiente > 0 && f.pendiente < f.total ? ` · de ${formatearMonedaExacta(f.total)}` : ''}</p>
                      {f.aviso && <p className="text-xs text-danger">{f.aviso}</p>}
                    </div>
                    <p className={`shrink-0 text-sm font-semibold tabular-nums ${f.pendiente < 0 ? 'text-success' : f.dias > 30 ? 'text-warning' : 'text-text'}`}>{formatearMonedaExacta(f.pendiente)}</p>
                  </li>
                ))}
              </ul>
            )}
          </section>

          <section className="space-y-2">
            <h3 className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Cobros</h3>
            {ficha.cobros.length === 0 ? (
              <p className="text-sm text-muted">Todavía no se registró ningún cobro de este cliente.</p>
            ) : (
              <ul className="divide-y divide-border rounded-xl border border-border">
                {ficha.cobros.map(c => {
                  const libre = Math.round((c.importe - c.aplicaciones.reduce((s, a) => s + a.monto, 0)) * 100) / 100
                  return (
                    <li key={c.id} className={`space-y-1.5 px-3 py-2.5 ${c.anulado ? 'opacity-60' : ''}`}>
                      <div className="flex items-center gap-3">
                        <p className="min-w-0 flex-1 break-words text-sm text-text">
                          <span className="font-medium">{formatearFecha(c.fecha)}</span> · {c.forma}{c.concepto ? ` · ${c.concepto}` : ''}{c.anulado ? ' · ANULADO' : ''}
                        </p>
                        <p className="shrink-0 text-sm font-semibold tabular-nums text-text">{formatearMonedaExacta(c.importe)}</p>
                      </div>
                      {c.aplicaciones.length > 0 && (
                        <ul className="space-y-1 pl-3">
                          {c.aplicaciones.map(a => (
                            <li key={a.id} className="flex items-center gap-2 text-xs text-muted">
                              <span className="min-w-0 flex-1 break-words">{a.comprobante ? comprobanteTexto(a.comprobante) : 'Comprobante'}: {formatearMonedaExacta(a.monto)}</span>
                              {gestiona && !c.anulado && (
                                <button type="button" onClick={() => quitar(a.id)} disabled={quitando} aria-label={`Sacar la aplicación a ${a.comprobante ? comprobanteTexto(a.comprobante) : 'este comprobante'}`}
                                  className="presionable flex size-11 items-center justify-center rounded-lg text-muted hover:bg-surface2 hover:text-brand-red disabled:opacity-50">
                                  <IconX size={14} aria-hidden />
                                </button>
                              )}
                            </li>
                          ))}
                        </ul>
                      )}
                      {!c.anulado && libre >= 0.01 && (
                        <div className="flex flex-wrap items-center justify-between gap-2 pl-3">
                          <p className="text-xs text-info">A cuenta: {formatearMonedaExacta(libre)}</p>
                          {gestiona && ficha.pendientes.some(p => p.pendiente > 0) && (
                            <button type="button" onClick={() => setAplicar(c)} className="presionable min-h-11 px-1 text-xs font-semibold underline underline-offset-4">Aplicar a facturas</button>
                          )}
                        </div>
                      )}
                    </li>
                  )
                })}
              </ul>
            )}
          </section>

          <section className="space-y-2">
            <h3 className="text-xs font-semibold uppercase tracking-wider text-accent-fg">Últimos comprobantes (de Posberry)</h3>
            {ficha.comprobantes.length === 0 ? (
              <p className="text-sm text-muted">No hay comprobantes.</p>
            ) : (
              <div className="overflow-x-auto rounded-xl border border-border">
                <table className="w-full text-sm">
                  <thead className="bg-surface2 text-left text-xs text-muted">
                    <tr><th className="px-3 py-2 font-medium">Fecha</th><th className="px-3 py-2 font-medium">Comprobante</th><th className="px-3 py-2 text-right font-medium">Total</th><th className="px-3 py-2 text-right font-medium">Debe</th></tr>
                  </thead>
                  <tbody className="divide-y divide-border">
                    {ficha.comprobantes.map(f => (
                      <tr key={f.id} className={f.anulada ? 'text-muted line-through' : ''}>
                        <td className="whitespace-nowrap px-3 py-2">{formatearFecha(f.fecha)}</td>
                        <td className="px-3 py-2">
                          {comprobanteTexto(f)}
                          {f.contado && <span className="ml-1.5 text-xs text-muted no-underline">contado</span>}
                          {f.anulada && <span className="ml-1.5 text-xs text-muted">anulada</span>}
                        </td>
                        <td className="whitespace-nowrap px-3 py-2 text-right tabular-nums">{formatearMonedaExacta(f.total)}</td>
                        <td className="whitespace-nowrap px-3 py-2 text-right tabular-nums">{Math.abs(f.pendiente) >= 0.01 ? formatearMonedaExacta(f.pendiente) : '—'}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
            <p className="text-xs text-muted">«Debe» parte de lo que Posberry tiene sin cobrar y le resta los cobros registrados acá.</p>
          </section>
        </div>
      </Modal>

      {cobrar && (
        <ModalCobro open onClose={() => setCobrar(false)} catalogos={catalogos} hoy={hoy} clienteInicial={ficha.clienteId} unidadInicial={UNIDAD_MAYORISTA} />
      )}
      {aplicar && (
        <ModalAplicar cobro={aplicar} pendientes={ficha.pendientes} onClose={() => setAplicar(null)} />
      )}
    </>
  )
}

/** T10: a qué local corresponde esta sucursal, para comparar la liquidación con Posberry. */
function LocalVinculado({ clienteId, local, locales, gestiona }: { clienteId: string; local: string | null; locales: string[]; gestiona: boolean }) {
  const [valor, setValor] = useState(local ?? '')
  const [guardando, startGuardar] = useTransition()
  const toast = useToast()
  function cambiar(nuevo: string) {
    const antes = valor
    setValor(nuevo)
    startGuardar(async () => {
      const r = await guardarLocalCliente(clienteId, nuevo || null)
      if (!r.ok) { setValor(antes); toast.error(r.error) }
      else toast.success(nuevo ? `Listo: vinculado a ${nuevo}` : 'Listo: ya no está vinculado a un local')
    })
  }
  return (
    <div className="space-y-1.5 rounded-xl border border-border bg-surface2 px-3 py-2.5">
      <label htmlFor="cliente-local" className="block text-xs text-muted">Local en el sistema</label>
      {gestiona ? (
        <select id="cliente-local" value={valor} onChange={e => cambiar(e.target.value)} disabled={guardando}
          className={`${controlClass} min-h-11 w-full sm:w-72`}>
          <option value="">Sin vincular</option>
          {locales.map(l => <option key={l} value={l}>{l}</option>)}
        </select>
      ) : (
        <p id="cliente-local" className="font-medium text-text">{valor || 'Sin vincular'}</p>
      )}
      <p className="text-xs text-muted">La liquidación semanal compara lo que este local cargó en Fudo con lo que la fábrica le facturó acá.</p>
    </div>
  )
}

function Dato({ titulo, valor, destacado }: { titulo: string; valor: string; destacado?: boolean }) {
  return (
    <div className="rounded-xl border border-border bg-surface2 px-3 py-2.5">
      <p className="text-xs text-muted">{titulo}</p>
      <p className={`tabular-nums text-text ${destacado ? 'text-lg font-semibold' : 'font-medium'}`}>{valor}</p>
    </div>
  )
}

function ModalAplicar({ cobro, pendientes, onClose }: { cobro: CobroFicha; pendientes: FacturaPendiente[]; onClose: () => void }) {
  const toast = useToast()
  const [pendiente, start] = useTransition()
  const libre = Math.round((cobro.importe - cobro.aplicaciones.reduce((s, a) => s + a.monto, 0)) * 100) / 100
  const [elegidas, setElegidas] = useState(() => propuestaInicial(pendientes))
  const { aplicaciones } = aplicacionesCobro(pendientes, elegidas, libre)

  function guardar() {
    if (aplicaciones.length === 0) { toast.error('Elegí al menos una factura.'); return }
    start(async () => {
      const r = await aplicarCobro(cobro.id, aplicaciones)
      if (!r.ok) { toast.error(r.error); return }
      toast.success('Listo: el cobro quedó aplicado')
      onClose()
    })
  }

  return (
    <Modal open onClose={onClose} title="Aplicar lo que está a cuenta" size="lg" pantallaCompletaMobile>
      <div className="space-y-5">
        <p className="text-sm text-text">
          Cobro del {formatearFecha(cobro.fecha)} ({cobro.forma}): quedan <span className="font-semibold tabular-nums">{formatearMonedaExacta(libre)}</span> sin aplicar.
        </p>
        <SeleccionFacturas facturas={pendientes} elegidas={elegidas} onCambiar={setElegidas} importe={libre} />
        <div className="sticky -bottom-4 -mx-4 -mb-4 grid grid-cols-2 gap-2 border-t border-border bg-surface px-4 pt-3 pb-[max(0.75rem,env(safe-area-inset-bottom))] sm:static sm:mx-0 sm:mb-0 sm:flex sm:justify-end sm:bg-transparent sm:px-0 sm:pb-0">
          <button type="button" onClick={onClose} disabled={pendiente} className={`${boton} border border-border text-text hover:bg-surface2`}>Cancelar</button>
          <button type="button" onClick={guardar} disabled={pendiente} className={`${boton} bg-accent text-black hover:opacity-90 disabled:opacity-50`}>
            {pendiente ? <Puntos /> : null} Aplicar
          </button>
        </div>
      </div>
    </Modal>
  )
}
