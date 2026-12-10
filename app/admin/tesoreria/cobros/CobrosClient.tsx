'use client'

import { useState, useTransition } from 'react'
import Link from 'next/link'
import { IconCash, IconChevronLeft, IconChevronRight, IconCircleX, IconFileDollar, IconPlus, IconReceipt2 } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import KpiCard from '@/components/ui/KpiCard'
import EmptyState from '@/components/ui/EmptyState'
import EstadoBadge from '@/components/ui/EstadoBadge'
import HistorialCambios from '@/components/ui/HistorialCambios'
import { controlClass } from '@/components/ui/Field'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { useToast } from '@/components/ui/ProveedorUI'
import { Puntos } from '@/components/ui/Cargando'
import { puede } from '@/lib/permisos/acceso'
import { formatearFecha, formatearMonedaExacta } from '@/lib/formato'
import type { EstadoCheque } from '@/lib/gastos/cheques'
import { anularCobro } from '../acciones'
import ModalCobro from './ModalCobro'

export interface CobroFila {
  id: string
  fecha: string
  cliente_id: string
  unidad: string
  forma_pago: string
  cuenta_id: string | null
  importe: number
  concepto: string | null
  created_at: string
  anulado_en: string | null
  anulado_motivo: string | null
  clientes: { nombre: string } | null
  cajas: { nombre: string } | null
  cheques: { id: string; numero: string; banco: string | null; estado: EstadoCheque; importe: number }[]
}

export interface CatalogosCobro {
  clientes: { id: string; nombre: string; cuit: string | null }[]
  unidades: string[]
  cuentas: { id: string; nombre: string; tipo: string; unidad: string | null }[]
  formas: { nombre: string; tipo: string }[]
}

const ETIQUETAS_HISTORIAL: Record<string, string> = {
  anulado_en: 'Anulado', anulado_motivo: 'Motivo de la anulación', importe: 'Importe', concepto: 'Concepto', fecha: 'Fecha',
}

function nombreMes(mes: string): string {
  const t = new Date(`${mes}-15T12:00:00`).toLocaleDateString('es-AR', { month: 'long', year: 'numeric' }).replace(' de ', ' ')
  return t.charAt(0).toUpperCase() + t.slice(1)
}
function sumarMes(mes: string, n: number): string {
  const [a, m] = mes.split('-').map(Number)
  const d = new Date(Date.UTC(a, m - 1 + n, 1))
  return `${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`
}

export default function CobrosClient({ cobros, errorCarga, catalogos, mes, mesHoy, hoy, abrirNuevo }: {
  cobros: CobroFila[]
  errorCarga: string | null
  catalogos: CatalogosCobro
  mes: string
  mesHoy: string
  hoy: string
  abrirNuevo: boolean
}) {
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const [nuevo, setNuevo] = useState(abrirNuevo && gestiona)
  const [cliente, setCliente] = useState('')
  const [unidad, setUnidad] = useState('')
  const [verAnulados, setVerAnulados] = useState(false)

  const vivos = cobros.filter(c => !c.anulado_en)
  const filtrar = (c: CobroFila) => (!cliente || c.cliente_id === cliente) && (!unidad || c.unidad === unidad)
  const vistos = cobros.filter(c => filtrar(c) && (verAnulados || !c.anulado_en))
  const enCuentas = vivos.filter(filtrar).filter(c => c.cuenta_id).reduce((s, c) => s + Number(c.importe), 0)
  const enCheques = vivos.filter(filtrar).filter(c => !c.cuenta_id).reduce((s, c) => s + Number(c.importe), 0)
  const anulados = cobros.filter(c => c.anulado_en && filtrar(c)).length
  const clientesDelMes = [...new Map(cobros.map(c => [c.cliente_id, c.clientes?.nombre ?? '—'])).entries()].sort((a, b) => a[1].localeCompare(b[1]))
  const unidadesDelMes = [...new Set(cobros.map(c => c.unidad))].sort()

  function cerrarNuevo() {
    setNuevo(false)
    // Que recargar no vuelva a abrir el formulario.
    const url = new URL(window.location.href)
    if (url.searchParams.has('nuevo')) { url.searchParams.delete('nuevo'); window.history.replaceState(null, '', url) }
  }

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconReceipt2}
        titulo="Cobros"
        descripcion="Lo que se cobra a mano: mayoristas, Supermax y otros. Los cheques van a la cartera. Lo de los locales con Fudo entra solo."
        acciones={
          <>
            <AyudaLink seccion="admin" ancla="tesoreria-cobros" />
            {gestiona && (
              <button type="button" onClick={() => setNuevo(true)}
                className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-semibold text-black hover:opacity-90">
                <IconPlus size={16} aria-hidden /> Registrar cobro
              </button>
            )}
          </>
        }
      />

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      <div className="flex flex-wrap items-center gap-2">
        <Link href={`/admin/tesoreria/cobros?mes=${sumarMes(mes, -1)}`} aria-label="Mes anterior"
          className="presionable flex size-11 items-center justify-center rounded-xl border border-border text-text hover:bg-surface2">
          <IconChevronLeft size={18} aria-hidden />
        </Link>
        <p className="min-w-36 text-center font-semibold text-text">{nombreMes(mes)}</p>
        {mes < mesHoy ? (
          <Link href={`/admin/tesoreria/cobros?mes=${sumarMes(mes, 1)}`} aria-label="Mes siguiente"
            className="presionable flex size-11 items-center justify-center rounded-xl border border-border text-text hover:bg-surface2">
            <IconChevronRight size={18} aria-hidden />
          </Link>
        ) : <span className="size-11" aria-hidden />}
      </div>

      <div className="grid gap-3 sm:grid-cols-2">
        <KpiCard icon={<IconCash size={18} aria-hidden />} label="Entró a las cuentas" value={formatearMonedaExacta(enCuentas)} detalle="efectivo y transferencias del mes" />
        <KpiCard icon={<IconFileDollar size={18} aria-hidden />} label="En cheques" value={formatearMonedaExacta(enCheques)} detalle="fueron a la cartera" />
      </div>

      <div className="grid gap-3 sm:grid-cols-[1fr_1fr_auto] sm:items-center">
        <select aria-label="Filtrar por cliente" value={cliente} onChange={e => setCliente(e.target.value)} className={`${controlClass} min-h-11`}>
          <option value="">Todos los clientes</option>
          {clientesDelMes.map(([id, nombre]) => <option key={id} value={id}>{nombre}</option>)}
        </select>
        <select aria-label="Filtrar por unidad" value={unidad} onChange={e => setUnidad(e.target.value)} className={`${controlClass} min-h-11`}>
          <option value="">Todas las unidades</option>
          {unidadesDelMes.map(u => <option key={u} value={u}>{u}</option>)}
        </select>
        {anulados > 0 && (
          <label className="flex min-h-11 cursor-pointer items-center gap-2 text-sm text-muted">
            <input type="checkbox" checked={verAnulados} onChange={e => setVerAnulados(e.target.checked)} className="size-5 accent-accent" />
            Ver anulados ({anulados})
          </label>
        )}
      </div>

      {vistos.length === 0 ? (
        <EmptyState icono={IconReceipt2} titulo={cobros.length ? 'No hay cobros con esos filtros' : 'No hay cobros este mes'}
          descripcion={gestiona ? 'Tocá «Registrar cobro» para cargar uno.' : 'Todavía no se cargó ninguno.'} />
      ) : (
        <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
          {vistos.map(c => <FilaCobro key={c.id} c={c} gestiona={gestiona} />)}
        </ul>
      )}

      <p className="text-xs text-muted">
        Un cobro en efectivo o por transferencia suma a su cuenta desde su fecha. Uno con cheques no suma a ninguna cuenta: los cheques
        quedan en la cartera (Tesorería › Cheques) hasta que se depositan o se usan para pagar.
      </p>

      {gestiona && <ModalCobro open={nuevo} onClose={cerrarNuevo} catalogos={catalogos} hoy={hoy} />}
    </div>
  )
}

function FilaCobro({ c, gestiona }: { c: CobroFila; gestiona: boolean }) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const [anulando, setAnulando] = useState(false)
  const [motivo, setMotivo] = useState('')
  const anulado = !!c.anulado_en
  // Un cheque que ya salió de la cartera ataja la anulación (la base lo vuelve a mirar).
  const usado = c.cheques.find(ch => ch.estado === 'endosado' || ch.estado === 'depositado')

  function anular() {
    if (!motivo.trim()) { toast.error('Contá por qué se anula el cobro.'); return }
    startTransition(async () => {
      const r = await anularCobro(c.id, motivo)
      if (!r.ok) { toast.error(r.error); return }
      toast.success(`Cobro anulado · ${formatearMonedaExacta(Number(c.importe))}`)
      setAnulando(false)
    })
  }

  return (
    <li className={`space-y-2 px-4 py-3 ${anulado ? 'opacity-70' : ''}`}>
      <div className="flex flex-wrap items-start justify-between gap-x-3 gap-y-1">
        <div className="min-w-0 flex-1 basis-56 space-y-0.5">
          <p className="font-medium text-text">{c.clientes?.nombre ?? 'Cliente'}<span className="font-normal text-muted"> · {c.unidad}</span></p>
          <p className="text-xs text-muted">
            {formatearFecha(c.fecha)} · {c.forma_pago}{c.cajas?.nombre ? ` · a ${c.cajas.nombre}` : ''}{c.concepto ? ` · ${c.concepto}` : ''}
          </p>
          {c.cheques.length > 0 && (
            <ul className="flex flex-wrap gap-x-3 gap-y-1 pt-0.5 text-xs text-text">
              {c.cheques.map(ch => (
                <li key={ch.id} className="inline-flex items-center gap-1.5">
                  N° {ch.numero}{ch.banco ? ` · ${ch.banco}` : ''} · <span className="tabular-nums">{formatearMonedaExacta(Number(ch.importe))}</span>
                  <EstadoBadge dominio="cheques" estado={ch.estado} />
                </li>
              ))}
            </ul>
          )}
          {anulado && <p className="text-xs text-muted">Anulado{c.anulado_motivo ? `: ${c.anulado_motivo}` : ''}</p>}
        </div>
        <p className={`shrink-0 font-semibold tabular-nums ${anulado ? 'text-muted line-through' : 'text-text'}`}>{formatearMonedaExacta(Number(c.importe))}</p>
      </div>
      {gestiona && !anulado && !anulando && (
        usado
          ? <p className="text-xs text-muted">No se puede anular: el cheque N° {usado.numero} ya está {usado.estado}.</p>
          : (
            <button type="button" onClick={() => setAnulando(true)}
              className="presionable min-h-11 inline-flex items-center gap-1.5 text-sm font-semibold text-text hover:underline">
              <IconCircleX size={15} className="text-brand-red" aria-hidden /> Anular
            </button>
          )
      )}
      {anulando && (
        <div className="space-y-2 rounded-xl border border-border bg-surface2 p-3">
          <p className="text-sm text-text">
            {c.cheques.length ? 'El cobro deja de contar y sus cheques salen de la cartera.' : 'El cobro deja de sumar a la cuenta.'} Queda en el historial.
          </p>
          <input aria-label="Motivo de la anulación" value={motivo} onChange={e => setMotivo(e.target.value)} maxLength={300}
            placeholder="Por ejemplo: cargado dos veces" className={`${controlClass} min-h-11`} />
          <div className="flex flex-wrap gap-2">
            <button type="button" onClick={anular} disabled={pendiente}
              className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-brand-red px-4 text-sm font-semibold text-white disabled:opacity-50">
              {pendiente ? <Puntos /> : <IconCircleX size={16} aria-hidden />} Anular el cobro
            </button>
            <button type="button" onClick={() => setAnulando(false)} disabled={pendiente}
              className="presionable min-h-11 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface">Cancelar</button>
          </div>
        </div>
      )}
      <HistorialCambios tabla="cobros" registroId={c.id} etiquetas={ETIQUETAS_HISTORIAL} />
    </li>
  )
}
