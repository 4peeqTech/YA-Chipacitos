'use client'

import { useState } from 'react'
import Link from 'next/link'
import { IconBuildingBank, IconPencil, IconPlus } from '@tabler/icons-react'
import PageHeader from '@/components/ui/PageHeader'
import EmptyState from '@/components/ui/EmptyState'
import { useAcceso } from '@/components/ui/AccesoModulos'
import { puede } from '@/lib/permisos/acceso'
import { formatearMonedaExacta } from '@/lib/formato'
import { TIPOS_CUENTA, type TipoCuenta } from '@/lib/gastos/formas'
import ModalCuenta, { type CuentaParam, type UnidadCuenta } from './ModalCuenta'

const fechaCorta = (f: string) => new Date(`${f}T12:00:00`).toLocaleDateString('es-AR', { day: '2-digit', month: '2-digit', year: 'numeric' })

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
  unidades: UnidadCuenta[]
  hoy: string
  nueva?: boolean
}) {
  const acceso = useAcceso()
  const gestiona = !!acceso && (acceso.esAdmin || puede(acceso, 'tesoreria.gestionar'))
  // ?nueva=1 abre el alta solo para quien puede crear cuentas. `cuenta: null` es una nueva.
  const [form, setForm] = useState<{ cuenta: CuentaParam | null } | null>(nueva && gestiona ? { cuenta: null } : null)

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
            onClick={() => setForm({ cuenta: null })}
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
                    onClick={() => setForm({ cuenta: c })}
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

      <ModalCuenta open={!!form} onClose={() => setForm(null)} cuenta={form?.cuenta ?? null} unidades={unidades} hoy={hoy} />
    </div>
  )
}
