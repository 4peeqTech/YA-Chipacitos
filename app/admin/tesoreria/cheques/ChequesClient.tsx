'use client'

import { useMemo, useState, type ReactNode } from 'react'
import { IconAlertTriangle, IconCircleCheck, IconCircleX, IconFileDollar, IconPlus, IconBuildingBank, IconTrash } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import KpiCard from '@/components/ui/KpiCard'
import EmptyState from '@/components/ui/EmptyState'
import EstadoBadge from '@/components/ui/EstadoBadge'
import HistorialCambios from '@/components/ui/HistorialCambios'
import Pestanas, { panelDe } from '@/components/ui/Pestanas'
import { Chip } from '@/components/ui/Chip'
import { ESTADOS } from '@/lib/estados'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { puede } from '@/lib/permisos/acceso'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import { agruparPropios, esPropio, tipoTexto, totalCheques, type ChequeFila, type EstadoCheque } from '@/lib/gastos/cheques'
import ModalCheque, { type AccionCheque } from './ModalCheque'
import ModalCartera from './ModalCartera'

export interface CuentaBanco {
  id: string
  nombre: string
  unidad: string | null
  activo: boolean | null
}

/** Un cheque de la vista con lo que la pantalla da por cargado. */
export type Cheque = ChequeFila & { id: string; fecha_cobro: string; importe: number; estado: EstadoCheque; numero: string }

type Pestana = 'propios' | 'terceros'
type FiltroTerceros = EstadoCheque | 'todos'

const ETIQUETAS_HISTORIAL: Record<string, string> = {
  estado: 'Estado', debito_fecha: 'Fecha del débito', deposito_fecha: 'Fecha del depósito', deposito_cuenta_id: 'Cuenta del depósito',
  rechazo_fecha: 'Fecha del rechazo', rechazo_motivo: 'Motivo del rechazo', pago_id: 'Pago', anulado_motivo: 'Motivo de la anulación',
}

const fecha = (f: string | null) => (f ? formatearFecha(f) : '—')
const botonSecundario = 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl border border-border px-3 text-sm font-semibold text-text hover:bg-surface2'

export default function ChequesClient({ cheques, errorCarga, bancos, hoy, pestanaInicial }: {
  cheques: ChequeFila[]
  errorCarga: string | null
  bancos: CuentaBanco[]
  hoy: string
  pestanaInicial: Pestana
}) {
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const [pestana, setPestana] = useState<Pestana>(pestanaInicial)
  const [accion, setAccion] = useState<AccionCheque | null>(null)
  const [cargar, setCargar] = useState(false)

  const lista = cheques.filter((c): c is Cheque => !!c.id && !!c.fecha_cobro && c.importe != null && !!c.estado && !!c.numero)
    .map(c => ({ ...c, importe: Number(c.importe) }))
  const propios = lista.filter(c => esPropio(c.tipo))
  const terceros = lista.filter(c => !esPropio(c.tipo))
  const aVencer = propios.filter(c => c.estado === 'entregado')
  const enCartera = terceros.filter(c => c.estado === 'en_cartera')

  // El historial guarda ids y claves: se muestran con su nombre.
  const valores = useMemo(() => {
    const cuentas = new Map<string, string>(bancos.map(b => [b.id, b.nombre]))
    const pagos = new Map<string, string>()
    for (const c of lista) {
      if (c.cuenta_id && c.cuenta_nombre) cuentas.set(c.cuenta_id, c.cuenta_nombre)
      if (c.deposito_cuenta_id && c.deposito_cuenta_nombre) cuentas.set(c.deposito_cuenta_id, c.deposito_cuenta_nombre)
      if (c.pago_id) pagos.set(c.pago_id, `pago a ${c.proveedor_nombre ?? 'un gasto sin proveedor'} del ${fecha(c.pago_fecha)}`)
    }
    const estados = ESTADOS.cheques as Record<string, { label: string }>
    const cuenta = (v: string) => cuentas.get(v) ?? 'otra cuenta'
    return {
      // Un cheque cambia de pago solo si el pago se anuló y volvió a la cartera.
      pago_id: (v: string) => pagos.get(v) ?? 'un pago anulado',
      cuenta_id: cuenta,
      deposito_cuenta_id: cuenta,
      estado: (v: string) => estados[v]?.label ?? v,
    }
  }, [lista, bancos])

  function cambiar(p: string) {
    const nueva = p === 'terceros' ? 'terceros' : 'propios'
    setPestana(nueva)
    // La pestaña queda en la dirección (volver atrás o compartir el link abre la misma).
    const url = new URL(window.location.href)
    if (nueva === 'terceros') url.searchParams.set('tab', 'terceros')
    else url.searchParams.delete('tab')
    window.history.replaceState(null, '', url)
  }

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconFileDollar}
        titulo="Cheques"
        descripcion="Los que emitimos y los que nos dieron: qué vence, qué hay en cartera y qué pasó con cada uno."
        acciones={
          <>
            <AyudaLink seccion="admin" ancla="tesoreria-cheques" />
            {gestiona && pestana === 'terceros' && (
              <button type="button" onClick={() => setCargar(true)}
                className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-semibold text-black hover:opacity-90">
                <IconPlus size={16} aria-hidden /> Cargar cheque a la cartera
              </button>
            )}
          </>
        }
      />

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      <Pestanas
        idBase="cheques"
        etiqueta="Qué cheques ver"
        activa={pestana}
        onCambiar={cambiar}
        items={[
          { id: 'propios', label: 'Propios a vencer', contador: aVencer.length },
          { id: 'terceros', label: 'Cartera de terceros', contador: enCartera.length },
        ]}
      />

      <div {...panelDe('cheques', pestana)} className="space-y-6">
        {pestana === 'propios'
          ? <Propios propios={propios} hoy={hoy} gestiona={gestiona} onAccion={setAccion} valores={valores} />
          : <Terceros terceros={terceros} hoy={hoy} gestiona={gestiona} onAccion={setAccion} valores={valores} />}
      </div>

      {gestiona && (
        <>
          <ModalCheque accion={accion} bancos={bancos} hoy={hoy} onClose={() => setAccion(null)} />
          <ModalCartera open={cargar} hoy={hoy} onClose={() => setCargar(false)} />
        </>
      )}
    </div>
  )
}

// ---------------------------------------------------------------------------- propios

function Propios({ propios, hoy, gestiona, onAccion, valores }: {
  propios: Cheque[]; hoy: string; gestiona: boolean; onAccion: (a: AccionCheque) => void; valores: Valores
}) {
  const [banco, setBanco] = useState<string>('todos')
  const todosVivos = propios.filter(c => c.estado === 'entregado')
  const porBanco = agruparPropios(todosVivos, hoy).porCuenta
  // Con un solo banco emisor no hay nada que filtrar.
  const filtroBanco = porBanco.length > 1 && porBanco.some(([c]) => c === banco) ? banco : 'todos'
  const delBanco = (c: Cheque) => filtroBanco === 'todos' || (c.cuenta_nombre ?? '—') === filtroBanco
  const vivos = todosVivos.filter(delBanco)
  const g = agruparPropios(vivos, hoy)
  const resueltos = propios.filter(c => c.estado !== 'entregado' && delBanco(c))
    .sort((a, b) => (b.updated_at ?? '').localeCompare(a.updated_at ?? '')).slice(0, 30)
  const fila = (c: Cheque) => <FilaCheque key={c.id} c={c} hoy={hoy} gestiona={gestiona} onAccion={onAccion} valores={valores} />

  return (
    <>
      <Resumen datos={[
        { icono: <IconFileDollar size={18} aria-hidden />, label: 'A vencer', valor: formatearMonedaExacta(g.total),
          detalle: vivos.length === 1 ? '1 cheque por debitarse' : `${vivos.length} cheques por debitarse` },
        { icono: <IconAlertTriangle size={18} aria-hidden />, label: 'Próximos 7 días', valor: formatearMonedaExacta(g.totalPronto),
          detalle: g.pronto.length === 1 ? '1 cheque' : `${g.pronto.length} cheques`, alerta: g.totalPronto > 0 },
      ]} />

      {porBanco.length > 1 && (
        <FilaChips etiqueta="Filtrar por banco">
          <Chip active={filtroBanco === 'todos'} onClick={() => setBanco('todos')}>Todos los bancos</Chip>
          {porBanco.map(([nombre, total]) => (
            <Chip key={nombre} active={filtroBanco === nombre} onClick={() => setBanco(nombre)}>
              {nombre} · {formatearMonedaExacta(total)}
            </Chip>
          ))}
        </FilaChips>
      )}

      {vivos.length === 0 ? (
        <EmptyState icono={IconFileDollar} titulo="No hay cheques propios por debitarse"
          descripcion="Se cargan al pagar con Cheque o E-Cheq desde la Agenda de pagos." />
      ) : (
        <div className="space-y-5">
          {g.pronto.length > 0 && (
            <Grupo titulo="En los próximos 7 días" total={g.totalPronto}>
              {g.pronto.map(fila)}
            </Grupo>
          )}
          {g.dias.map(d => (
            <Grupo key={d.fecha} titulo={`Se cobran el ${formatearFecha(d.fecha, 'larga')}`} total={d.total}>
              {d.cheques.map(fila)}
            </Grupo>
          ))}
        </div>
      )}

      {resueltos.length > 0 && (
        <details className="group">
          <summary className="presionable flex min-h-11 cursor-pointer list-none items-center text-sm font-semibold text-muted hover:text-text">
            Ya resueltos ({resueltos.length}): debitados, rechazados y anulados
          </summary>
          <ul className="mt-2 divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
            {resueltos.map(fila)}
          </ul>
        </details>
      )}

      <p className="text-xs text-muted">
        El gasto queda pagado al entregar el cheque. La cuenta lo descuenta recién cuando marcás «Se debitó», así el saldo coincide
        con el home banking. Si lo rechazan, vuelve a deberse su importe y el gasto vuelve a la Agenda de pagos.
      </p>
    </>
  )
}

// ---------------------------------------------------------------------------- terceros

const FILTROS: { value: FiltroTerceros; label: string }[] = [
  { value: 'en_cartera', label: 'En cartera' },
  { value: 'endosado', label: 'Endosados' },
  { value: 'depositado', label: 'Depositados' },
  { value: 'rechazado', label: 'Rechazados' },
  { value: 'anulado', label: 'Anulados' },
  { value: 'todos', label: 'Todos' },
]

function Terceros({ terceros, hoy, gestiona, onAccion, valores }: {
  terceros: Cheque[]; hoy: string; gestiona: boolean; onAccion: (a: AccionCheque) => void; valores: Valores
}) {
  const [filtro, setFiltro] = useState<FiltroTerceros>('en_cartera')
  const enCartera = terceros.filter(c => c.estado === 'en_cartera')
  const vistos = filtro === 'todos' ? terceros : terceros.filter(c => c.estado === filtro)
  const total = totalCheques(vistos)
  const cuenta = (e: FiltroTerceros) => (e === 'todos' ? terceros.length : terceros.filter(c => c.estado === e).length)

  return (
    <>
      <Resumen datos={[
        { icono: <IconFileDollar size={18} aria-hidden />, label: 'En cartera', valor: formatearMonedaExacta(totalCheques(enCartera)),
          detalle: enCartera.length === 1 ? '1 cheque para pagar o depositar' : `${enCartera.length} cheques para pagar o depositar` },
        { icono: <IconAlertTriangle size={18} aria-hidden />, label: 'Vencidos en cartera',
          valor: formatearMonedaExacta(totalCheques(enCartera.filter(c => c.fecha_cobro < hoy))),
          detalle: 'ya se pueden depositar', alerta: enCartera.some(c => c.fecha_cobro < hoy) },
      ]} />

      <FilaChips etiqueta="Filtrar por estado">
        {FILTROS.map(f => (
          <Chip key={f.value} active={filtro === f.value} onClick={() => setFiltro(f.value)}>{f.label} ({cuenta(f.value)})</Chip>
        ))}
      </FilaChips>

      {vistos.length === 0 ? (
        <EmptyState icono={IconFileDollar}
          titulo={filtro === 'en_cartera' ? 'No hay cheques en la cartera' : 'No hay cheques en este estado'}
          descripcion={filtro === 'en_cartera'
            ? 'Los cheques que te dan los clientes entran acá. Mientras no esté Registrar cobro, cargalos con «Cargar cheque a la cartera».'
            : 'Probá con otro filtro.'} />
      ) : (
        <Grupo titulo={FILTROS.find(f => f.value === filtro)?.label ?? ''} total={total}>
          {vistos.map(c => <FilaCheque key={c.id} c={c} hoy={hoy} gestiona={gestiona} onAccion={onAccion} valores={valores} />)}
        </Grupo>
      )}

      <p className="text-xs text-muted">
        Un cheque de la cartera sirve para pagarle a un proveedor (desde la Agenda de pagos, con «Cheque de terceros») o se deposita
        en un banco. Si lo rechazan después de endosarlo, vuelve a deberse su importe en ese pago.
      </p>
    </>
  )
}

// ---------------------------------------------------------------------------- filas

type Valores = Record<string, (v: string) => string>

/**
 * Los totales de arriba. En el celular, una sola tarjeta de dos columnas (dos
 * KpiCard lado a lado no entran a 375 px); desde sm, las KpiCard de siempre.
 */
function Resumen({ datos }: { datos: { icono: ReactNode; label: string; valor: string; detalle: string; alerta?: boolean }[] }) {
  return (
    <>
      <div className="grid grid-cols-2 divide-x divide-border rounded-2xl border border-border bg-surface sm:hidden">
        {datos.map(d => (
          <div key={d.label} className="min-w-0 px-3 py-2.5">
            <p className="truncate text-xs uppercase tracking-wider text-muted">{d.label}</p>
            <p className={`text-base font-bold tabular-nums ${d.alerta ? 'text-warning' : 'text-text'}`}>{d.valor}</p>
            <p className="text-xs leading-snug text-muted">{d.detalle}</p>
          </div>
        ))}
      </div>
      <div className="hidden gap-3 sm:grid sm:grid-cols-2">
        {datos.map(d => <KpiCard key={d.label} icon={d.icono} label={d.label} value={d.valor} detalle={d.detalle} tono={d.alerta ? 'alerta' : 'neutro'} />)}
      </div>
    </>
  )
}

/** Chips de filtro: en el celular, una fila que se desliza; desde sm, envuelven. */
function FilaChips({ etiqueta, children }: { etiqueta: string; children: ReactNode }) {
  return (
    <div role="group" aria-label={etiqueta} className="-mx-4 flex gap-2 overflow-x-auto px-4 pb-1 sm:mx-0 sm:flex-wrap sm:overflow-visible sm:px-0 sm:pb-0 [&>*]:shrink-0">
      {children}
    </div>
  )
}

function Grupo({ titulo, total, children }: { titulo: string; total: number; children: React.ReactNode }) {
  return (
    <section aria-label={titulo} className="space-y-2">
      <h2 className="flex flex-wrap items-baseline justify-between gap-2 text-sm font-semibold text-muted">
        <span>{titulo}</span>
        <span className="tabular-nums text-text">{formatearMonedaExacta(total)}</span>
      </h2>
      <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">{children}</ul>
    </section>
  )
}

function detalleDe(c: Cheque): string {
  if (esPropio(c.tipo)) {
    return [`A ${c.proveedor_nombre ?? 'un gasto sin proveedor'}`, `se cobra el ${fecha(c.fecha_cobro)}`, c.cuenta_nombre && `desde ${c.cuenta_nombre}`]
      .filter(Boolean).join(' · ')
  }
  return [`De ${c.librador ?? 'librador sin cargar'}`, c.cuit_librador && `CUIT ${c.cuit_librador}`, `se cobra el ${fecha(c.fecha_cobro)}`]
    .filter(Boolean).join(' · ')
}

function queLePaso(c: Cheque): string | null {
  switch (c.estado) {
    case 'debitado': return `Debitado el ${fecha(c.debito_fecha)}.`
    case 'endosado': return `Endosado a ${c.proveedor_nombre ?? 'un proveedor'} en el pago del ${fecha(c.pago_fecha)}.`
    case 'depositado': return `Depositado en ${c.deposito_cuenta_nombre ?? 'un banco'} el ${fecha(c.deposito_fecha)}.`
    case 'rechazado': {
      const partes = [`Rechazado el ${fecha(c.rechazo_fecha)}${c.rechazo_motivo ? `: ${c.rechazo_motivo}` : ''}.`]
      if (c.deposito_fecha) partes.push(`Se descontó de ${c.deposito_cuenta_nombre ?? 'la cuenta'} ese día.`)
      if (Number(c.revertido ?? 0) > 0) partes.push(`Volvieron a deberse ${formatearMonedaExacta(Number(c.revertido))} en el pago a ${c.proveedor_nombre ?? 'el proveedor'}.`)
      return partes.join(' ')
    }
    case 'anulado': return `Anulado${c.anulado_motivo ? `: ${c.anulado_motivo}` : ''}.`
    default: return null
  }
}

function FilaCheque({ c, hoy, gestiona, onAccion, valores }: {
  c: Cheque; hoy: string; gestiona: boolean; onAccion: (a: AccionCheque) => void; valores: Valores
}) {
  const propio = esPropio(c.tipo)
  const atrasado = c.fecha_cobro < hoy && (c.estado === 'entregado' || c.estado === 'en_cartera')
  const nota = queLePaso(c)
  const botones: { tipo: AccionCheque['tipo']; texto: string; icono: React.ReactNode; principal?: boolean }[] = !gestiona ? []
    : propio && c.estado === 'entregado' ? [
      { tipo: 'debitar', texto: 'Se debitó', icono: <IconCircleCheck size={16} aria-hidden />, principal: true },
      { tipo: 'rechazar', texto: 'Lo rechazaron', icono: <IconCircleX size={16} className="text-brand-red" aria-hidden /> },
    ]
    : !propio && c.estado === 'en_cartera' ? [
      { tipo: 'depositar', texto: 'Depositar', icono: <IconBuildingBank size={16} aria-hidden />, principal: true },
      { tipo: 'rechazar', texto: 'Lo rechazaron', icono: <IconCircleX size={16} className="text-brand-red" aria-hidden /> },
      ...(c.cobro_id ? [] : [{ tipo: 'anular' as const, texto: 'Anular', icono: <IconTrash size={16} aria-hidden /> }]),
    ]
    : !propio && (c.estado === 'endosado' || c.estado === 'depositado') ? [
      { tipo: 'rechazar', texto: 'Lo rechazaron', icono: <IconCircleX size={16} className="text-brand-red" aria-hidden /> },
    ]
    : []

  return (
    <li className={`space-y-2 px-4 py-3 ${c.estado === 'anulado' ? 'opacity-70' : ''}`}>
      <div className="flex flex-wrap items-start justify-between gap-x-3 gap-y-1">
        <div className="min-w-0 flex-1 basis-56 space-y-0.5">
          <p className="flex flex-wrap items-center gap-x-2 gap-y-1 font-medium text-text">
            <span>{tipoTexto(c.tipo)} N° {c.numero}{!propio && c.banco ? ` · ${c.banco}` : ''}</span>
            <EstadoBadge dominio="cheques" estado={c.estado} />
          </p>
          <p className="text-xs text-muted">{detalleDe(c)}</p>
          {nota && <p className="text-xs text-text">{nota}</p>}
          {atrasado && (
            <p className="flex items-center gap-1.5 text-xs font-medium text-warning">
              <IconAlertTriangle size={14} className="shrink-0" aria-hidden />
              {propio ? 'Ya pasó la fecha de cobro: fijate en el home banking si se debitó.' : 'Ya se puede depositar.'}
            </p>
          )}
        </div>
        <p className={`shrink-0 font-semibold tabular-nums ${c.estado === 'anulado' ? 'line-through text-muted' : 'text-text'}`}>
          {formatearMonedaExacta(c.importe)}
        </p>
      </div>
      {botones.length > 0 && (
        <div className="flex flex-wrap gap-2">
          {botones.map(b => (
            <button key={b.tipo} type="button" onClick={() => onAccion({ tipo: b.tipo, cheque: c })}
              className={b.principal
                ? 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl bg-accent px-3 text-sm font-semibold text-black hover:opacity-90'
                : botonSecundario}>
              {b.icono} {b.texto}
            </button>
          ))}
        </div>
      )}
      <HistorialCambios tabla="cheques" registroId={c.id} etiquetas={ETIQUETAS_HISTORIAL} valores={valores} />
    </li>
  )
}
