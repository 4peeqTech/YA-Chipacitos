'use client'

import { useState, useTransition } from 'react'
import Link from 'next/link'
import { IconAlertTriangle, IconArrowLeft, IconBuildingStore, IconLink, IconTags } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import EmptyState from '@/components/ui/EmptyState'
import Pestanas, { panelDe } from '@/components/ui/Pestanas'
import { Puntos } from '@/components/ui/Cargando'
import { useToast } from '@/components/ui/ProveedorUI'
import { formatearMonedaExacta } from '@/lib/formato'
import type { Database } from '@/lib/database.types'
import type { ProveedorGasto } from '@/lib/gastos/modelo'
import type { CuentaPlan } from '@/lib/gastos/plan'
import { guardarEquivalenciaFudo, guardarProveedorFudo } from '../acciones'
import CampoCuenta from '../CampoCuenta'
import { CampoProveedor } from '../CamposCarga'

type Etiqueta = Database['public']['Functions']['gastos_fudo_etiquetas']['Returns'][number]
type NombreFudo = Database['public']['Functions']['gastos_fudo_proveedores_lista']['Returns'][number]
type Vista = 'cuentas' | 'proveedores'

const botonSecundario = 'presionable min-h-11 inline-flex items-center justify-center gap-1.5 rounded-xl border border-border px-4 text-sm font-semibold text-text hover:bg-surface2 disabled:opacity-50'
const plural = (n: number, uno: string, varios: string) => `${n} ${n === 1 ? uno : varios}`

function Fila({ e, cuentas }: { e: Etiqueta; cuentas: CuentaPlan[] }) {
  const toast = useToast()
  const [guardando, startTransition] = useTransition()
  // Optimista: el select muestra la elegida mientras se guarda.
  const [cuenta, setCuenta] = useState(e.cuenta ?? '')
  const sinClasificar = Number(e.sin_clasificar)
  const aMano = Number(e.a_mano)
  const locales = (e.locales ?? []).map(l => l.replace(/^YA! /, '')).join(', ')

  function elegir(nueva: string) {
    if (nueva === cuenta) return
    const antes = cuenta
    setCuenta(nueva)
    startTransition(async () => {
      const r = await guardarEquivalenciaFudo({ texto: e.texto ?? '', cuenta: nueva })
      if (!r.ok) { setCuenta(antes); toast.error(r.error); return }
      const nombre = cuentas.find(c => c.codigo === nueva)?.nombre ?? nueva
      toast.success(nueva
        ? `Listo: ${plural(r.data, 'gasto pasa', 'gastos pasan')} a ${nombre}. Los que vengan de Fudo, también.`
        : `Sin equivalencia: ${plural(r.data, 'gasto vuelve', 'gastos vuelven')} a sin clasificar.`)
    })
  }

  return (
    <li className="grid gap-3 px-4 py-4 md:grid-cols-2 md:items-start">
      <div className="min-w-0 space-y-1">
        <p className="break-words font-medium text-text">{e.texto ?? 'Sin categoría ni proveedor en Fudo'}</p>
        <p className="text-xs text-muted">
          {plural(Number(e.gastos), 'gasto', 'gastos')} · <span className="tabular-nums">{formatearMonedaExacta(Number(e.monto ?? 0))}</span>
          {locales && <> · {locales}</>}
        </p>
        <p className="flex flex-wrap gap-x-3 gap-y-1 text-xs">
          {sinClasificar > 0 && <span className="font-semibold text-warning">{plural(sinClasificar, 'sin cuenta', 'sin cuenta')}</span>}
          {aMano > 0 && <span className="text-muted">{plural(aMano, 'clasificado a mano', 'clasificados a mano')}: no se tocan</span>}
        </p>
      </div>
      {e.etiqueta ? (
        <div className="flex items-start gap-2">
          <div className="min-w-0 flex-1">
            <CampoCuenta
              cuentas={cuentas}
              value={cuenta}
              onChange={elegir}
              actual={e.cuenta ? { codigo: e.cuenta, nombre: e.cuenta_nombre ?? e.cuenta } : null}
              permitirVacio
              disabled={guardando}
            />
          </div>
          {guardando && <span className="mt-3"><Puntos /></span>}
        </div>
      ) : (
        <p className="text-sm text-muted">
          Fudo no dice qué son: clasificalos uno por uno desde{' '}
          <Link href="/admin/gastos?periodo=todo&origen=fudo&cuenta=sin" className="font-semibold text-text underline decoration-accent decoration-2 underline-offset-4">Gastos</Link>.
        </p>
      )}
    </li>
  )
}

function FilaProveedor({ n, proveedores, cuentas }: { n: NombreFudo; proveedores: ProveedorGasto[]; cuentas: CuentaPlan[] }) {
  const toast = useToast()
  const [guardando, startTransition] = useTransition()
  // Optimista: muestra lo elegido mientras se guarda.
  const [elegido, setElegido] = useState({ id: n.proveedor_id ?? '', noEs: n.no_es_proveedor })
  const impagos = Number(n.impagos)
  const locales = (n.locales ?? []).map(l => l.replace(/^YA! /, '')).join(', ')
  const sinVincular = !elegido.id && !elegido.noEs

  function guardar(id: string, noEs: boolean, nombre: string) {
    if (id === elegido.id && noEs === elegido.noEs) return
    const antes = elegido
    setElegido({ id, noEs })
    startTransition(async () => {
      const r = await guardarProveedorFudo({ texto: n.texto, proveedorId: id || null, noEsProveedor: noEs })
      if (!r.ok) { setElegido(antes); toast.error(r.error); return }
      toast.success(id
        ? `Listo: ${plural(r.data, 'gasto queda', 'gastos quedan')} a nombre de ${nombre}. Los que vengan de Fudo, también.`
        : noEs ? `Listo: ${n.texto} no es un proveedor. Sus gastos se pagan de a uno.`
        : `${n.texto} quedó sin vincular.`)
    })
  }

  return (
    <li className="grid gap-3 px-4 py-4 md:grid-cols-2 md:items-start">
      <div className="min-w-0 space-y-1">
        <p className="break-words font-medium text-text">{n.texto}</p>
        <p className="text-xs text-muted">
          {plural(Number(n.gastos), 'gasto', 'gastos')} · <span className="tabular-nums">{formatearMonedaExacta(Number(n.monto ?? 0))}</span>
          {locales && <> · {locales}</>}
        </p>
        <p className="flex flex-wrap gap-x-3 gap-y-1 text-xs">
          {sinVincular && <span className="font-semibold text-warning">Sin vincular</span>}
          {impagos > 0 && <span className="text-muted">{plural(impagos, 'sin pagar', 'sin pagar')}</span>}
        </p>
      </div>
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1 space-y-1">
          {sinVincular && n.sugerido_id && (
            <button type="button" disabled={guardando} className={`${botonSecundario} w-full`}
              onClick={() => guardar(n.sugerido_id, false, n.sugerido_nombre)}>
              <IconLink size={16} aria-hidden /> Vincular con {n.sugerido_nombre}
            </button>
          )}
          <CampoProveedor
            proveedores={proveedores}
            value={elegido.id}
            proveedorActual={n.proveedor_id ?? ''}
            onElegir={p => guardar(p?.id ?? '', false, p?.nombre ?? '')}
            sinProveedor={false}
            motivo=""
            onSinProveedor={() => {}}
            onMotivo={() => {}}
            cuentas={cuentas}
            invalido={false}
            disabled={guardando || elegido.noEs}
            permitirSinProveedor={false}
            nombreInicial={n.texto}
          />
          <label className="flex min-h-11 cursor-pointer items-center gap-2 text-sm text-text">
            <input type="checkbox" className="size-4 accent-accent" checked={elegido.noEs} disabled={guardando}
              onChange={e => guardar('', e.target.checked, '')} />
            No es un proveedor
          </label>
        </div>
        {guardando && <span className="mt-3"><Puntos /></span>}
      </div>
    </li>
  )
}

export default function ClasificarClient({ etiquetas, nombres, proveedores, cuentas, vistaInicial, error }: {
  etiquetas: Etiqueta[]
  nombres: NombreFudo[]
  proveedores: ProveedorGasto[]
  cuentas: CuentaPlan[]
  vistaInicial: Vista
  error: boolean
}) {
  const [vista, setVista] = useState<Vista>(vistaInicial)
  const sinClasificar = etiquetas.reduce((s, e) => s + Number(e.sin_clasificar), 0)
  const sinVincular = nombres.filter(n => !n.proveedor_id && !n.no_es_proveedor).length

  return (
    <div className="space-y-6">
      <PageHeader
        icono={IconTags}
        titulo="Clasificar gastos de Fudo"
        descripcion="Elegí a qué cuenta va cada cosa que los locales cargan en Fudo y de qué proveedor es. Vale para los gastos que ya están y para los que vengan."
        acciones={<Link href="/admin/gastos" className={botonSecundario}><IconArrowLeft size={16} aria-hidden /> Gastos</Link>}
      />

      {error ? (
        <p className="flex items-start gap-2 rounded-xl border border-warning bg-warning-bg px-4 py-3 text-sm font-medium text-warning">
          <IconAlertTriangle size={16} className="mt-0.5 shrink-0" aria-hidden />
          No pudimos traer los gastos de Fudo. Recargá la página; si sigue pasando, avisanos.
        </p>
      ) : etiquetas.length === 0 ? (
        <div className="overflow-hidden rounded-2xl border border-border">
          <EmptyState icono={IconTags} titulo="Todavía no hay gastos de Fudo" descripcion="Aparecen acá cuando se traen de los locales desde Gastos." />
        </div>
      ) : (
        <>
          <Pestanas
            idBase="clasificar"
            etiqueta="Qué clasificar"
            activa={vista}
            onCambiar={id => setVista(id as Vista)}
            items={[
              { id: 'cuentas', label: 'Cuentas', icon: <IconTags size={16} aria-hidden /> },
              { id: 'proveedores', label: 'Proveedores', icon: <IconBuildingStore size={16} aria-hidden />, contador: sinVincular || undefined },
            ]}
          />
          {vista === 'cuentas' ? (
            <section {...panelDe('clasificar', 'cuentas')} className="space-y-2">
              <p className="text-sm text-muted">
                {sinClasificar === 0 ? 'Todos los gastos de Fudo tienen cuenta.' : `${plural(sinClasificar, 'gasto de Fudo sin cuenta', 'gastos de Fudo sin cuenta')}.`}
                {' '}Lo que dice Fudo es la categoría del gasto, o el proveedor si no tiene categoría. Lo que clasificaste a mano no se toca.
              </p>
              <ul className="divide-y divide-border rounded-2xl border border-border bg-surface">
                {etiquetas.map(e => <Fila key={e.etiqueta ?? '—'} e={e} cuentas={cuentas} />)}
              </ul>
            </section>
          ) : (
            <section {...panelDe('clasificar', 'proveedores')} className="space-y-2">
              <p className="text-sm text-muted">
                {sinVincular === 0 ? 'Todos los nombres de Fudo están resueltos.' : `${plural(sinVincular, 'nombre de Fudo sin vincular', 'nombres de Fudo sin vincular')}.`}
                {' '}Con el proveedor elegido, sus facturas se pueden pagar juntas. Si el nombre no es de un proveedor (Cadetería, Logística), marcalo: esos gastos se pagan de a uno.
              </p>
              {nombres.length === 0 ? (
                <div className="overflow-hidden rounded-2xl border border-border">
                  <EmptyState icono={IconBuildingStore} titulo="Ningún gasto de Fudo trae proveedor" descripcion="Cuando un local cargue uno con proveedor, aparece acá para vincularlo." />
                </div>
              ) : (
                <ul className="divide-y divide-border rounded-2xl border border-border bg-surface">
                  {nombres.map(n => <FilaProveedor key={n.etiqueta} n={n} proveedores={proveedores} cuentas={cuentas} />)}
                </ul>
              )}
            </section>
          )}
        </>
      )}
    </div>
  )
}
