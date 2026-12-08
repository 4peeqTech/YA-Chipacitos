'use client'

import { useState } from 'react'
import TablaMaestra from '@/components/ui/TablaMaestra'
import { controlClass } from '@/components/ui/Field'
import { useToasts, ToastStack } from '@/components/ui/Toast'

interface Unidad {
  id: string
  sucursal: string
  activo: boolean | null
  tipo: string
  razon_social_id: string | null
  cuenta_local_id: string | null
}
interface Razon { id: string; nombre: string; condicion_iva: string; activo: boolean }

const TIPOS: { valor: string; label: string }[] = [
  { valor: 'local', label: 'Local' },
  { valor: 'fabrica', label: 'Fábrica' },
  { valor: 'deposito', label: 'Depósito' },
  { valor: 'churreria', label: 'Churrería' },
  { valor: 'administracion', label: 'Administración' },
]
const CONDICION: Record<string, string> = { RI: 'Responsable inscripto', monotributo: 'Monotributo', exento: 'Exento' }

/**
 * Parámetros › Unidades y razones sociales (Gastos y pagos G2). Las razones
 * sociales dicen si una unidad registra los gastos sin IVA (responsable
 * inscripto); las unidades son las de locales_config: solo las de tipo Local
 * son sucursales.
 */
export default function UnidadesClient({ unidadesIniciales, razonesIniciales }: { unidadesIniciales: Unidad[]; razonesIniciales: Razon[] }) {
  const toast = useToasts()
  const [errorCarga, setErrorCarga] = useState('')
  const [unidades, setUnidades] = useState<Unidad[]>(unidadesIniciales)
  const [razones, setRazones] = useState<Razon[]>(razonesIniciales)
  const [guardando, setGuardando] = useState<string | null>(null)

  // Las razones sociales se editan arriba: al abrir el selector se vuelven a traer.
  async function cargar() {
    const res = await fetch('/api/unidades')
    if (!res.ok) { setErrorCarga('No pudimos traer las razones sociales. Recargá la página.'); return }
    const d = await res.json() as { unidades: Unidad[]; razones: Razon[] }
    setErrorCarga('')
    setUnidades(d.unidades)
    setRazones(d.razones)
  }

  async function guardar(u: Unidad, cambios: { tipo?: string; razon_social_id?: string | null }) {
    setGuardando(u.id)
    const res = await fetch('/api/unidades', {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ id: u.id, ...cambios }),
    })
    setGuardando(null)
    const d = await res.json().catch(() => ({}))
    if (!res.ok) { toast.error(d.error || 'No se pudo guardar'); return }
    setUnidades(prev => prev.map(x => (x.id === u.id ? { ...x, ...cambios } : x)))
    toast.success(`${u.sucursal}: guardado`)
  }

  return (
    <div className="space-y-8">
      <TablaMaestra
        titulo="Razones sociales"
        singular="razón social"
        descripcion="Con qué CUIT factura cada unidad. Si es responsable inscripta, sus gastos con Factura A suman sin IVA."
        apiPath="/api/razones-sociales"
        onCambio={() => void cargar()}
        camposExtra={[
          { key: 'cuit', label: 'CUIT', tipo: 'texto', placeholder: '30-12345678-9', inputMode: 'numeric' },
          { key: 'condicion_iva', label: 'Condición frente al IVA', tipo: 'select', opciones: Object.entries(CONDICION).map(([valor, label]) => ({ valor, label })) },
        ]}
        resumenFila={r => <span className="text-muted"> · {r.cuit ? `CUIT ${String(r.cuit)} · ` : ''}{CONDICION[String(r.condicion_iva)] ?? ''}</span>}
      />

      <section className="space-y-3" aria-labelledby="titulo-unidades">
        <div>
          <h2 id="titulo-unidades" className="text-lg font-bold text-text">Unidades</h2>
          <p className="mt-0.5 text-sm text-muted">A qué unidad se le carga cada gasto. Solo las de tipo Local son sucursales (las que se eligen en Usuarios y en los pedidos).</p>
        </div>
        {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}
        {unidades.length > 0 && (
          <ul className="divide-y divide-border rounded-xl border border-border">
            {unidades.map(u => {
              const razon = razones.find(r => r.id === u.razon_social_id)
              return (
                <li key={u.id} className={`grid grid-cols-1 items-center gap-2 px-3 py-3 sm:grid-cols-[minmax(0,1fr)_11rem_14rem] ${u.activo ? '' : 'opacity-60'}`}>
                  <div className="min-w-0">
                    <p className="font-medium text-text">{u.sucursal}</p>
                    <p className="text-xs text-muted">
                      {u.activo ? 'Activa' : 'Inactiva'}
                      {razon ? ` · ${CONDICION[razon.condicion_iva] ?? razon.condicion_iva}` : ' · Sin razón social'}
                      {guardando === u.id && ' · Guardando…'}
                    </p>
                  </div>
                  <label className="block">
                    <span className="sr-only">Tipo de {u.sucursal}</span>
                    <select
                      className={controlClass}
                      value={u.tipo}
                      disabled={guardando === u.id}
                      onChange={e => guardar(u, { tipo: e.target.value })}
                    >
                      {TIPOS.map(t => <option key={t.valor} value={t.valor}>{t.label}</option>)}
                    </select>
                  </label>
                  <label className="block">
                    <span className="sr-only">Razón social de {u.sucursal}</span>
                    <select
                      className={controlClass}
                      value={u.razon_social_id ?? ''}
                      disabled={guardando === u.id}
                      onFocus={() => void cargar()}
                      onChange={e => guardar(u, { razon_social_id: e.target.value || null })}
                    >
                      <option value="">Sin razón social</option>
                      {razones.filter(r => r.activo || r.id === u.razon_social_id).map(r => <option key={r.id} value={r.id}>{r.nombre}</option>)}
                    </select>
                  </label>
                </li>
              )
            })}
          </ul>
        )}
      </section>
      <ToastStack toasts={toast.toasts} onDismiss={toast.dismiss} />
    </div>
  )
}
