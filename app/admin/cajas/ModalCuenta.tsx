'use client'

import { useRef, useState, useTransition } from 'react'
import { unstable_rethrow } from 'next/navigation'
import Modal from '@/components/ui/Modal'
import DatePicker from '@/components/ui/DatePicker'
import CampoImporte from '@/components/ui/CampoImporte'
import { Field, controlClass } from '@/components/ui/Field'
import { useToast } from '@/components/ui/ProveedorUI'
import { useRevisarPantalla } from '@/components/ui/useRevisarPantalla'
import { sinConfirmar } from '@/lib/errores'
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

/** La razón social de una cuenta es la de su unidad (Unidades y razones sociales). */
export interface UnidadCuenta {
  nombre: string
  activa: boolean
  razonSocial: string | null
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

const conBanco = (t: string) => t === 'banco' || t === 'mercado_pago' || t === 'tarjeta' || t === 'otra'

function formInicial(c: CuentaParam | null, tipo: TipoCuenta): Form {
  if (!c) return { id: null, nombre: '', tipo, unidad: '', banco: '', aliasCbu: '', saldo: null, fecha: '', activo: true, diaCierre: '' }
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

/** Lo que quedó guardado, para usarla en el momento sin esperar a que se actualice la página. */
export interface CuentaGuardada { id: string; nombre: string; tipo: TipoCuenta; unidad: string | null; diaCierre: number | null; activa: boolean }

interface Props {
  open: boolean
  onClose: () => void
  /** null: una cuenta nueva. */
  cuenta: CuentaParam | null
  /** null: todavía no llegaron. */
  unidades: UnidadCuenta[] | null
  hoy: string
  /** Solo estos tipos (al agregar una cuenta desde un pago: los que sirven para esa forma). */
  tipos?: TipoCuenta[]
  onGuardada?: (guardada: CuentaGuardada) => void
}

// En el celular el aviso aparece debajo de lo que se ve: se corre hasta él una vez.
const mostrar = (e: HTMLElement | null) => e?.scrollIntoView({ block: 'center' })

/** Alta y edición de una cuenta: Parámetros › Cuentas y, sin salir del pago, «Agregar cuenta» (23-12, Ceci). */
export default function ModalCuenta(props: Props) {
  // Se cortó internet al guardar: al cerrar se actualiza la pantalla, por si la cuenta quedó guardada.
  const [, revisar] = useRevisarPantalla()
  const corte = useRef(false)
  function cerrar() {
    if (corte.current) { corte.current = false; revisar() }
    props.onClose()
  }
  return (
    <Modal open={props.open} onClose={cerrar} title={props.cuenta ? 'Editar cuenta' : 'Nueva cuenta'} size="lg">
      <Cuerpo {...props} onClose={cerrar} onCorte={() => { corte.current = true }} />
    </Modal>
  )
}

// El cuerpo se monta al abrir (Modal no dibuja nada cerrado): arranca limpio cada vez.
function Cuerpo({ onClose, cuenta, unidades, hoy, tipos, onGuardada, onCorte }: Props & { onCorte: () => void }) {
  const toast = useToast()
  const [form, setForm] = useState<Form>(() => formInicial(cuenta, tipos?.[0] ?? 'efectivo'))
  const [intento, setIntento] = useState(false)
  const [pendiente, startTransition] = useTransition()
  const [aviso, setAviso] = useState<string | null>(null)

  const set = <K extends keyof Form>(k: K, v: Form[K]) => setForm(f => ({ ...f, [k]: v }))

  const error = !form.nombre.trim() ? 'Poné el nombre de la cuenta.'
    : form.saldo != null && !form.fecha ? 'Poné la fecha del saldo inicial.'
    : form.saldo == null && form.fecha ? 'Poné el saldo inicial (o borrá la fecha).'
    : null

  const unidadElegida = unidades?.find(u => u.nombre === form.unidad)
  const ayudaUnidad = !form.unidad ? 'De quién es la cuenta: el local, la fábrica o administración.'
    : !unidadElegida ? 'No pudimos traer los datos de esta unidad. Recargá la página.'
    : unidadElegida.razonSocial ? `Razón social: ${unidadElegida.razonSocial}.`
    : 'Esta unidad no tiene razón social. Se asigna en Unidades y razones sociales.'

  // Una tarjeta guarda lo que se debe; el resto, lo que hay: al pasar de una a otra
  // el número cambia de sentido, así que se vuelve a pedir.
  function cambiarTipo(t: TipoCuenta) {
    setForm(f => {
      const cruza = (f.tipo === 'tarjeta') !== (t === 'tarjeta')
      return { ...f, tipo: t, ...(cruza && f.saldo != null ? { saldo: null } : {}) }
    })
  }

  function guardar() {
    setIntento(true)
    if (error) return
    const f = form
    setAviso(null)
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
      }).catch((e: unknown) => {
        unstable_rethrow(e)
        onCorte()
        setAviso(`${sinConfirmar(e, 'la cuenta quedó guardada')} Lo que cargaste sigue acá: cerrá esta ventana y fijate si ya aparece en la lista, o probá de nuevo.`)
        return null
      })
      if (!r) return
      if (!r.ok) { toast.error(r.error); return }
      toast.success(f.id ? `${f.nombre}: guardada` : `${f.nombre}: agregada`)
      onGuardada?.({
        id: r.data, nombre: f.nombre.trim(), tipo: f.tipo, unidad: f.unidad || null,
        diaCierre: f.tipo === 'tarjeta' && f.diaCierre ? Number(f.diaCierre) : null, activa: f.activo,
      })
      onClose()
    })
  }

  const opcionesTipo = tipos ?? (Object.keys(TIPOS_CUENTA) as TipoCuenta[])

  return (
    <div className="space-y-4">
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label="Nombre" obligatorio>
          <input className={controlClass} value={form.nombre} onChange={e => set('nombre', e.target.value)} maxLength={80} aria-label="Nombre" placeholder="Caja Paraguay, Banco Galicia…" />
        </Field>
        <Field label="Tipo" obligatorio>
          <select className={controlClass} value={form.tipo} onChange={e => cambiarTipo(e.target.value as TipoCuenta)} aria-label="Tipo">
            {opcionesTipo.map(t => <option key={t} value={t}>{TIPOS_CUENTA[t]}</option>)}
          </select>
        </Field>
        <Field label="Unidad" ayuda={ayudaUnidad}>
          <select className={controlClass} value={form.unidad} onChange={e => set('unidad', e.target.value)} disabled={!unidades} aria-label="Unidad">
            <option value="">{unidades ? 'Sin unidad' : 'Cargando…'}</option>
            {/* Si la unidad no vino en la lista, se sigue viendo la que tiene la cuenta. */}
            {form.unidad && !unidadElegida && <option value={form.unidad}>{form.unidad}</option>}
            {(unidades ?? []).filter(u => u.activa || u.nombre === form.unidad).map(u => <option key={u.nombre} value={u.nombre}>{u.nombre}</option>)}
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
      {/* Desde un pago la cuenta es para usarla ya: no se ofrece crearla apagada. */}
      {!tipos && (
        <label className="flex min-h-11 items-center gap-3 text-sm text-text">
          <input type="checkbox" checked={form.activo} onChange={e => set('activo', e.target.checked)} className="h-5 w-5 accent-[var(--color-accent)]" />
          Activa (se puede elegir al pagar y al transferir entre cuentas)
        </label>
      )}
      {tipos && form.saldo == null && (
        <p className="text-xs text-muted">Podés pagar sin cargar el saldo inicial, pero Tesorería no va a calcular el saldo de esta cuenta hasta que lo cargues en Parámetros › Cuentas.</p>
      )}
      {cuenta?.saldo_inicial != null && (
        <p className="text-xs text-muted">Cambiar el saldo inicial o su fecha recalcula todo el saldo de la cuenta. Queda en el historial.</p>
      )}
      {intento && error && <p role="alert" className="text-sm font-medium text-brand-red">{error}</p>}
      {aviso && <p ref={mostrar} role="alert" className="rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning">{aviso}</p>}
      <div className="flex gap-2">
        <button type="button" onClick={onClose} className="presionable min-h-11 flex-1 rounded-xl border border-border text-sm font-semibold text-text hover:bg-surface2">
          Cancelar
        </button>
        <button type="button" onClick={guardar} disabled={pendiente} className="presionable min-h-11 flex-1 rounded-xl bg-accent text-sm font-bold text-black hover:opacity-90 disabled:opacity-40">
          {pendiente ? 'Guardando…' : 'Guardar'}
        </button>
      </div>
    </div>
  )
}
