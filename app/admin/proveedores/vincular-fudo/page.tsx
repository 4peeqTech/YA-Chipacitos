import { redirect } from 'next/navigation'
import { createClientTipado } from '@/lib/supabase/server'
import { consultarCuentasGastos } from '@/app/admin/gastos/datos'
import { cargarNombresFudo } from './datos'
import VincularFudoClient from './VincularFudoClient'

export const metadata = { title: 'Vincular proveedores de Fudo | YA! Chipacitos' }

export default async function VincularFudoPage() {
  const fudo = await cargarNombresFudo()
  if (!fudo) redirect('/admin/proveedores')

  const supabase = await createClientTipado()
  const [proveedores, cuentas] = await Promise.all([
    supabase.from('proveedores').select('id, nombre, estado, cuenta, plazo_dias, plazos_cuotas').order('nombre'),
    consultarCuentasGastos(supabase),
  ])
  if (proveedores.error) console.error(proveedores.error)

  return (
    <VincularFudoClient
      nombres={fudo.nombres}
      proveedores={proveedores.data ?? []}
      cuentas={cuentas}
      error={fudo.error || proveedores.error != null}
    />
  )
}
