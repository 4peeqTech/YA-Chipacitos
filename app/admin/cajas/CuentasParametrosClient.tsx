'use client'

import { useState, useTransition } from 'react'
import Link from 'next/link'
import { IconBuildingBank, IconPencil, IconPlus } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import Modal from '@/components/ui/Modal'
import EmptyState from '@/components/ui/EmptyState'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { Field, controlClass } from '@/components/ui/Field'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { useToast } from '@/components/ui/ProveedorUI'
import { puede } from '@/lib/permisos/acceso'
import { formatearMonedaExacta } from '@/lib/formato'
import { TIPOS_CUENTA, type TipoCuenta } from '@/lib/gastos/formas'
import { guardarCuenta } from '../tesoreria/acciones'

export interface CuentaParam {
  id: string
  nombre: string
  activo: boolean | null
  tipo: string
  unidad: string | null
  banco: string | null
  alias_cbu: string | null
  saldo_inicial: number | null
  saldo_inicial_fecha: string | null
  dia_cierre: number | null
}

interface Form {
  id: string | null
  nombre: string
  tipo: TipoCuenta
  unidad: string
  banco: string
  aliasCbu: string
  /** Para una tarjeta, lo que se debe (se guarda en negativo). */
  saldo: number | null
  fecha: string
  activo: boolean
  /** G8: día de cierre de una tarjeta (vacío: las cuotas arrancan el mes siguiente). */
  diaCierre: string
}

const VACIO: Form = { id: null, nombre: '', tipo: 'efectivo', unidad: '', banco: '', aliasCbu: '', saldo: null, fecha: '', activo: true, diaCierre: '' }
const conBanco = (t: string) => t === 'banco' || t === 'mercado_pago' || t === 'tarjeta' || t === 'otra'
const fechaCorta = (f: string) => new Date(`${f}T12:00:00`).toLocaleDateString('es-AR', { day: '2-digit', month: '2-digit', year: 'numeric' })

function desdeCuenta(c: CuentaParam): Form {
  return {
    id: c.id,
    nombre: c.nombre,
    tipo: (c.tipo as TipoCuenta) ?? 'efectivo',
    unidad: c.unidad ?? '',
    banco: c.banco ?? '',
    aliasCbu: c.alias_cbu ?? '',
    saldo: c.saldo_inicial == null ? null : c.tipo === 'tarjeta' ? -c.saldo_inicial : c.saldo_inicial,
    fecha: c.saldo_inicial_fecha ?? '',
    activo: c.activo !== false,
    diaCierre: c.dia_cierre == null ? '' : String(c.dia_cierre),
  }
}

function saldoTexto(c: CuentaParam): string {
  if (c.saldo_inicial == null || !c.saldo_inicial_fecha) return 'Sin saldo inicial'
  return c.tipo === 'tarjeta'
    ? `Debía ${formatearMonedaExacta(-c.saldo_inicial)} al ${fechaCorta(c.saldo_inicial_fecha)}`
    : `Saldo inicial ${formatearMonedaExacta(c.saldo_inicial)} al ${fechaCorta(c.saldo_inicial_fecha)}`
}

/**
 * Parámetros › Cuentas (G4): cajas, bancos, Mercado Pago y tarjetas. El saldo
 * inicial con su fecha es el punto de partida del saldo que calcula Tesorería.
 */
export default function CuentasParametrosClient({ cuentas, errorCarga, unidades, hoy, nueva = false }: {
  cuentas: CuentaParam[]
  errorCarga: string | null
  /** La razón social de una cuenta es la de su unidad (Unidades y razones sociales). */
  unidades: { nombre: string; activa: boolean; razonSocial: string | null }[]
  hoy: string
  nueva?: boolean
}) {
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const toast = useToast()
  // ?nueva=1 abre el alta solo para quien puede crear cuentas.
  const [form, setForm] = useState<Form | null>(nueva && gestiona ? { ...VACIO, fecha: '' } : null)
  const [intento, setIntento] = useState(false)
  const [pendiente, startTransition] = useTransition()

  const set = <K extends keyof Form>(k: K, v: Form[K]) => setForm(f => (f ? { ...f, [k]: v } : f))

  const error = !form ? null
    : !form.nombre.trim() ? 'Poné el nombre de la cuenta.'
    : form.saldo != null && !form.fecha ? 'Poné la fecha del saldo inicial.'
    : form.saldo == null && form.fecha ? 'Poné el saldo inicial (o borrá la fecha).'
    : null

  const unidadElegida = unidades.find(u => u.nombre === form?.unidad)
  const razonSocial = unidadElegida?.razonSocial
  const ayudaUnidad = !form?.unidad ? 'De quién es la cuenta: el local, la fábrica o administración.'
    : !unidadElegida ? 'No pudimos traer los datos de esta unidad. Recargá la página.'
    : razonSocial ? `Razón social: ${razonSocial}.`
    : 'Esta unidad no tiene razón social. Se asigna en Unidades y razones sociales.'

  // Una tarjeta guarda lo que se debe; el resto, lo que hay: al pasar de una a otra
  // el número cambia de sentido, así que se vuelve a pedir.
  function cambiarTipo(t: TipoCuenta) {
    setForm(f => {
      if (!f) return f
      const cruza = (f.tipo === 'tarjeta') !== (t === 'tarjeta')
      return { ...f, tipo: t, ...(cruza && f.saldo != null ? { saldo: null } : {}) }
    })
  }

  function abrir(f: Form) {
    setIntento(false)
    setForm(f)
  }

  function guardar() {
    setIntento(true)
    if (!form || error) return
    const f = form
    startTransition(async () => {
      const r = await guardarCuenta({
        id: f.id,
        nombre: f.nombre.trim(),
        tipo: f.tipo,
        unidad: f.unidad || null,
        banco: conBanco(f.tipo) ? f.banco.trim() || null : null,
        aliasCbu: conBanco(f.tipo) ? f.aliasCbu.trim() || null : null,
        saldoInicial: f.saldo == null ? null : f.tipo === 'tarjeta' ? -f.saldo : f.saldo,
        saldoInicialFecha: f.fecha || null,
        activo: f.activo,
        diaCierre: f.tipo === 'tarjeta' && f.diaCierre ? Number(f.diaCierre) : null,
      })
      if (!r.ok) { toast.error(r.error); return }
      toast.success(f.id ? `${f.nombre}: guardada` : `${f.nombre}: agregada`)
      setForm(null)
    })
  }

  const ordenadas = [...cuentas].sort((a, b) => Number(b.activo !== false) - Number(a.activo !== false) || a.nombre.localeCompare(b.nombre))

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconBuildingBank}
        titulo="Cuentas"
        descripcion="Cajas, bancos, Mercado Pago y tarjetas. El saldo inicial con su fecha es desde donde se calcula el saldo en Tesorería."
        acciones={gestiona && (
          <button
            type="button"
            onClick={() => abrir({ ...VACIO, fecha: '' })}
            className="presionable min-h-11 inline-flex items-center gap-1.5 rounded-xl bg-accent px-4 text-sm font-semibold text-black hover:opacity-90"
          >
            <IconPlus size={16} aria-hidden /> Agregar
          </button>
        )}
      />

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}
      {!gestiona && (
        <p className="text-sm text-muted">Para agregar o editar cuentas hace falta el permiso «Registrar cobros, movimientos, ajustes y cheques».</p>
      )}

      {cuentas.length === 0 && !errorCarga ? (
        <EmptyState icono={IconBuildingBank} titulo="Todavía no hay cuentas" descripcion="Agregá las cajas de cada local, los bancos y Mercado Pago." />
      ) : (
        <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
          {ordenadas.map(c => {
            const extra = [c.banco, c.alias_cbu].filter(Boolean).join(' · ')
            return (
              <li key={c.id} className={`flex flex-wrap items-center gap-x-3 gap-y-2 px-4 py-3 ${c.activo === false ? 'opacity-60' : ''}`}>
                <div className="min-w-0 flex-1 basis-56">
                  <p className="font-medium text-text">{c.nombre}</p>
                  <p className="text-xs text-muted">
                    {TIPOS_CUENTA[c.tipo as TipoCuenta] ?? c.tipo} · {c.unidad ?? 'Sin unidad'}{extra ? ` · ${extra}` : ''}
                    {c.activo === false && ' · Inactiva'}
                  </p>
                  <p className={`text-xs ${c.saldo_inicial == null ? 'font-semibold text-warning' : 'text-muted'}`}>{saldoTexto(c)}</p>
                </div>
                {gestiona && (
                  <button
                    type="button"
                    onClick={() => abrir(desdeCuenta(c))}
                    aria-label={`Editar ${c.nombre}`}
                    className="presionable flex h-11 w-11 items-center justify-center rounded-xl border border-border text-muted hover:bg-surface2 hover:text-text"
                  >
                    <IconPencil size={16} aria-hidden />
                  </button>
                )}
              </li>
            )
          })}
        </ul>
      )}

      <p className="text-sm text-muted">
        El saldo de cada cuenta y sus movimientos están en{' '}
        <Link href="/admin/tesoreria/cuentas" className="font-semibold text-text underline decoration-2 underline-offset-4">Tesorería › Cuentas</Link>.
      </p>

      <Modal open={!!form} onClose={() => setForm(null)} title={form?.id ? 'Editar cuenta' : 'Nueva cuenta'} size="lg">
        {form && (
          <div className="space-y-4">
            <div className="grid gap-4 sm:grid-cols-2">
              <Field label="Nombre" obligatorio>
                <input className={controlClass} value={form.nombre} onChange={e => set('nombre', e.target.value)} maxLength={80} aria-label="Nombre" placeholder="Caja Paraguay, Banco Galicia…" />
              </Field>
              <Field label="Tipo" obligatorio>
                <select className={controlClass} value={form.tipo} onChange={e => cambiarTipo(e.target.value as TipoCuenta)} aria-label="Tipo">
                  {(Object.keys(TIPOS_CUENTA) as TipoCuenta[]).map(t => <option key={t} value={t}>{TIPOS_CUENTA[t]}</option>)}
                </select>
              </Field>
              <Field label="Unidad" ayuda={ayudaUnidad}>
                <select className={controlClass} value={form.unidad} onChange={e => set('unidad', e.target.value)} aria-label="Unidad">
                  <option value="">Sin unidad</option>
                  {/* Si la unidad no vino en la lista, se sigue viendo la que tiene la cuenta. */}
                  {form.unidad && !unidadElegida && <option value={form.unidad}>{form.unidad}</option>}
                  {unidades.filter(u => u.activa || u.nombre === form.unidad).map(u => <option key={u.nombre} value={u.nombre}>{u.nombre}</option>)}
                </select>
              </Field>
              {conBanco(form.tipo) && (
                <>
                  <Field label={form.tipo === 'tarjeta' ? 'Banco emisor' : 'Banco'}>
                    <input className={controlClass} value={form.banco} onChange={e => set('banco', e.target.value)} maxLength={80} aria-label="Banco" />
                  </Field>
                  <Field label={form.tipo === 'tarjeta' ? 'Últimos números' : 'Alias o CBU'}>
                    <input className={controlClass} value={form.aliasCbu} onChange={e => set('aliasCbu', e.target.value)} maxLength={80} aria-label="Alias o CBU" />
                  </Field>
                  {form.tipo === 'tarjeta' && (
                    <Field label="Día de cierre" ayuda="Opcional. Una compra antes de ese día entra en el resumen del mismo mes; sin día, en el del mes siguiente.">
                      <select className={controlClass} value={form.diaCierre} onChange={e => set('diaCierre', e.target.value)} aria-label="Día de cierre">
                        <option value="">Sin día de cierre</option>
                        {Array.from({ length: 31 }, (_, i) => i + 1).map(d => <option key={d} value={String(d)}>{d}</option>)}
                      </select>
                    </Field>
                  )}
                </>
              )}
              <Field
                label={form.tipo === 'tarjeta' ? 'Deuda inicial' : 'Saldo inicial'}
                ayuda={form.tipo === 'tarjeta' ? 'Lo que se debía de la tarjeta al empezar ese día.' : 'Lo que había en la cuenta al empezar ese día. Desde ese día suma todo; lo anterior, no.'}
              >
                <CampoImporte value={form.saldo} onChange={v => set('saldo', v)} ariaLabel={form.tipo === 'tarjeta' ? 'Deuda inicial' : 'Saldo inicial'} placeholder="0,00" />
              </Field>
              <Field label="Fecha del saldo inicial">
                <DatePicker value={form.fecha} onChange={v => set('fecha', v)} max={hoy} limpiable ariaLabel="Fecha del saldo inicial" />
              </Field>
            </div>
            <label className="flex min-h-11 items-center gap-3 text-sm text-text">
              <input type="checkbox" checked={form.activo} onChange={e => set('activo', e.target.checked)} className="h-5 w-5 accent-[var(--color-accent)]" />
              Activa (se puede elegir al pagar y al transferir entre cuentas)
            </label>
            {form.id && cuentas.find(c => c.id === form.id)?.saldo_inicial != null && (
              <p className="text-xs text-muted">Cambiar el saldo inicial o su fecha recalcula todo el saldo de la cuenta. Queda en el historial.</p>
            )}
            {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}
            <div className="flex gap-2">
              <button type="button" onClick={() => setForm(null)} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2">
                Cancelar
              </button>
              <button type="button" onClick={guardar} disabled={pendiente} className="presionable min-h-11 flex-1 rounded-xl bg-accent text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
                {pendiente ? 'Guardando…' : 'Guardar'}
              </button>
            </div>
          </div>
        )}
      </Modal>
    </div>
  )
}
