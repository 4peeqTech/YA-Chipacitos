'use client'

import { useState, useTransition } from 'react'
import { IconAlertTriangle, IconPlugConnected } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import AyudaLink from '@/components/ui/AyudaLink'
import EmptyState from '@/components/ui/EmptyState'
import HistorialCambios from '@/components/ui/HistorialCambios'
import { controlClass } from '@/components/ui/Field'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { useToast } from '@/components/ui/ProveedorUI'
import { puede } from '@/lib/permisos/acceso'
import { formatearFechaHora, formatearMonedaExacta } from '@/lib/formato'
import { TIPOS_CUENTA, type TipoCuenta } from '@/lib/gastos/formas'
import { guardarMedioFudo } from '../tesoreria/acciones'

export interface MedioFudo {
  id: string
  local: string
  medio: string
  cuenta_id: string | null
  no_suma: boolean
  /** T8: días que tarda en acreditarse (proyección de fondos). */
  dias_acreditacion: number
  /** Lo cobrado en 60 días, solo de los sin mapear. */
  importe60: number | null
}

export interface CuentaMedio {
  id: string
  nombre: string
  tipo: string
  unidad: string | null
  activo: boolean | null
}

const NO_SUMA = '__no_suma__'

export default function MediosFudoClient({ medios, cuentas, ultimaImportacion, errorCarga }: {
  medios: MedioFudo[]
  cuentas: CuentaMedio[]
  ultimaImportacion: Record<string, string>
  errorCarga: string | null
}) {
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  const locales = [...new Set(medios.map(m => m.local))]
  const sinMapear = medios.filter(m => !m.cuenta_id && !m.no_suma)

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconPlugConnected}
        titulo="Medios de pago"
        descripcion="A qué cuenta entra lo que cada local cobra en Fudo o Posberry, por medio de pago. Un medio sin cuenta no suma en ningún saldo."
        acciones={<AyudaLink seccion="admin" ancla="parametros-medios-fudo" />}
      />

      {errorCarga && <p role="alert" className="text-sm text-brand-red">{errorCarga}</p>}

      {sinMapear.length > 0 && (
        <p className="flex items-start gap-2 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning">
          <IconAlertTriangle size={16} className="mt-0.5 shrink-0" aria-hidden />
          <span>
            {sinMapear.length === 1 ? '1 medio no tiene cuenta' : `${sinMapear.length} medios no tienen cuenta`}: lo cobrado con ellos no suma en ningún saldo.
            Elegí la cuenta, o «No suma» si a propósito no va a ninguna (por ejemplo, tarjetas o PedidosYa).
          </span>
        </p>
      )}

      {medios.length === 0 ? (
        <EmptyState icono={IconPlugConnected} titulo="Todavía no hay medios de pago"
          descripcion="Aparecen solos la primera vez que se traen los cobros de los locales (al abrir Tesorería › Cuentas o con el cron de la noche)." />
      ) : (
        <div className="space-y-5">
          {locales.map(local => (
            <section key={local} aria-label={local} className="space-y-2">
              <h2 className="flex flex-wrap items-baseline justify-between gap-2 text-sm font-semibold text-muted">
                <span>{local}</span>
                <span className="text-xs font-normal">
                  {ultimaImportacion[local] ? `Cobros traídos ${formatearFechaHora(ultimaImportacion[local])}` : 'Todavía sin cobros traídos'}
                </span>
              </h2>
              <ul className="divide-y divide-border overflow-hidden rounded-xl border border-border bg-surface">
                {medios.filter(m => m.local === local).map(m => (
                  <FilaMedio key={m.id} m={m} cuentas={cuentas} gestiona={gestiona} />
                ))}
              </ul>
            </section>
          ))}
        </div>
      )}
    </div>
  )
}

function FilaMedio({ m, cuentas, gestiona }: { m: MedioFudo; cuentas: CuentaMedio[]; gestiona: boolean }) {
  const toast = useToast()
  const [pendiente, startTransition] = useTransition()
  const [valor, setValor] = useState(m.no_suma ? NO_SUMA : m.cuenta_id ?? '')
  const [dias, setDias] = useState(String(m.dias_acreditacion ?? 0))
  const [diasGuardados, setDiasGuardados] = useState(m.dias_acreditacion ?? 0)
  const sinMapear = !valor
  // Primero las cuentas del local.
  const opciones = [...cuentas].sort((a, b) => Number(b.unidad === m.local) - Number(a.unidad === m.local) || a.nombre.localeCompare(b.nombre))

  function cambiar(v: string) {
    const antes = valor
    setValor(v)
    startTransition(async () => {
      const r = await guardarMedioFudo({ id: m.id, cuentaId: v && v !== NO_SUMA ? v : null, noSuma: v === NO_SUMA })
      if (!r.ok) { setValor(antes); toast.error(r.error); return }
      const c = cuentas.find(x => x.id === v)
      toast.success(v === NO_SUMA ? `${m.medio}: no suma en ninguna cuenta` : c ? `${m.medio} de ${m.local} → ${c.nombre}` : `${m.medio}: sin cuenta`)
    })
  }

  // T8: los días se guardan al salir del campo (o con Enter), solo si cambiaron.
  function guardarDias() {
    const n = Number(dias)
    if (dias.trim() === '' || !Number.isInteger(n) || n < 0 || n > 60) {
      toast.error('Los días de acreditación van de 0 a 60.')
      setDias(String(diasGuardados))
      return
    }
    if (n === diasGuardados) return
    startTransition(async () => {
      const r = await guardarMedioFudo({ id: m.id, cuentaId: valor && valor !== NO_SUMA ? valor : null, noSuma: valor === NO_SUMA, diasAcreditacion: n })
      if (!r.ok) { setDias(String(diasGuardados)); toast.error(r.error); return }
      setDiasGuardados(n)
      toast.success(n === 0 ? `${m.medio} de ${m.local}: entra el mismo día` : `${m.medio} de ${m.local}: se acredita a los ${n} ${n === 1 ? 'día' : 'días'}`)
    })
  }

  return (
    <li className={`space-y-2 px-4 py-3 ${sinMapear ? 'bg-warning-bg' : ''}`}>
      <div className="flex flex-wrap items-center justify-between gap-x-3 gap-y-2">
        <div className="min-w-0 flex-1 basis-40">
          <p className="font-medium text-text">{m.medio}</p>
          {sinMapear && (
            <p className="text-xs font-medium text-warning">
              Sin cuenta{m.importe60 ? ` · ${formatearMonedaExacta(m.importe60)} cobrados en 60 días que no suman` : ''}
            </p>
          )}
        </div>
        <select aria-label={`Cuenta de ${m.medio} en ${m.local}`} value={valor} onChange={e => cambiar(e.target.value)} disabled={!gestiona || pendiente}
          className={`${controlClass} min-h-11 w-full sm:w-72 ${sinMapear ? 'border-warning' : ''}`}>
          <option value="">Sin cuenta</option>
          <option value={NO_SUMA}>No suma a ninguna cuenta</option>
          {opciones.map(c => <option key={c.id} value={c.id}>{c.nombre} · {TIPOS_CUENTA[c.tipo as TipoCuenta] ?? c.tipo}{c.unidad ? ` · ${c.unidad}` : ''}</option>)}
        </select>
        {valor && valor !== NO_SUMA && (
          <label className="flex shrink-0 items-center gap-2 whitespace-nowrap text-sm text-muted">
            Se acredita en
            <input type="number" inputMode="numeric" min={0} max={60} step={1} value={dias}
              onChange={e => setDias(e.target.value)} onBlur={guardarDias}
              onKeyDown={e => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur() }}
              disabled={!gestiona || pendiente} aria-label={`Días de acreditación de ${m.medio} en ${m.local}`}
              className={`${controlClass} min-h-11 w-20 text-right tabular-nums`} />
            días
          </label>
        )}
      </div>
      <HistorialCambios tabla="cuentas_medios_fudo" registroId={m.id}
        etiquetas={{ cuenta_id: 'Cuenta', no_suma: 'No suma', dias_acreditacion: 'Días de acreditación' }}
        valores={{ cuenta_id: v => cuentas.find(c => c.id === v)?.nombre ?? 'otra cuenta' }} />
    </li>
  )
}
