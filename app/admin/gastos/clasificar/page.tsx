import { redirect } from 'next/navigation'
import { createClientTipado } from '@/lib/supabase/server'
import { consultarCuentasGastos } from '../datos'
import ClasificarClient from './ClasificarClient'

export const metadata = {
  title: 'Clasificar gastos de Fudo | YA! Chipacitos',
}

export default async function ClasificarPage({ searchParams }: { searchParams: Promise<{ vista?: string | string[] }> }) {
  const { vista } = await searchParams
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  // Las funciones piden la pantalla Clasificar (_gastos_clasificar): sin ella, las listas llegan vacías.
  const [etiquetas, nombres, proveedores, cuentas] = await Promise.all([
    supabase.rpc('gastos_fudo_etiquetas'),
    supabase.rpc('gastos_fudo_proveedores_lista'),
    supabase.from('proveedores').select('id, nombre, estado, cuenta, plazo_dias, plazos_cuotas').order('nombre'),
    consultarCuentasGastos(supabase),
  ])
  const error = etiquetas.error ?? nombres.error ?? proveedores.error
  if (error) console.error(error)

  return (
    <ClasificarClient
      etiquetas={etiquetas.data ?? []}
      nombres={nombres.data ?? []}
      proveedores={proveedores.data ?? []}
      cuentas={cuentas}
      vistaInicial={vista === 'proveedores' ? 'proveedores' : 'cuentas'}
      error={error != null}
    />
  )
}
