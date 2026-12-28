import Link from 'next/link'
import { TIPOS_CUENTA, type TipoCuenta } from '@/lib/gastos/formas'
import { cuentaOperable, faltaSaldoInicial, type CuentaResumen } from './tipos'

const texto = (c: CuentaResumen) =>
  `${c.nombre} · ${TIPOS_CUENTA[c.tipo as TipoCuenta] ?? c.tipo}${c.unidad ? ` · ${c.unidad}` : ''}`

/**
 * Las opciones de un desplegable de cuentas de Tesorería. Las que no tienen saldo inicial
 * se ven apagadas y con el motivo (23-12, Ceci: no aparecían y parecía que faltaba cargarlas).
 */
export default function OpcionesCuenta({ cuentas, vacia = 'Elegí una cuenta' }: { cuentas: CuentaResumen[]; vacia?: string }) {
  return (
    <>
      <option value="">{vacia}</option>
      {cuentas.filter(cuentaOperable).map(c => <option key={c.id} value={c.id}>{texto(c)}</option>)}
      {cuentas.filter(faltaSaldoInicial).map(c => <option key={c.id} value={c.id} disabled>{texto(c)} (falta el saldo inicial)</option>)}
    </>
  )
}

/** Dónde se arregla lo que está apagado. No dibuja nada si todas tienen saldo inicial. */
export function AvisoSinSaldoInicial({ cuentas }: { cuentas: CuentaResumen[] }) {
  if (!cuentas.some(faltaSaldoInicial)) return null
  return (
    <p className="text-sm text-muted">
      Las cuentas apagadas no tienen saldo inicial. Se carga en{' '}
      <Link href="/admin/cajas" className="font-semibold text-text underline decoration-2 underline-offset-4">Parámetros › Cuentas</Link>.
    </p>
  )
}
