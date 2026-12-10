import { createClientTipado } from '@/lib/supabase/server'
import { redirect } from 'next/navigation'
import { hoyISOArgentina } from '@/lib/fechas'
import RecurrentesClient from './RecurrentesClient'
import { consultarCatalogosPago, consultarCuentasGastos, consultarLocales, generarRecurrentes } from '../datos'

export const metadata = {
  title: 'Gastos que se repiten | YA! Chipacitos',
}

export default async function RecurrentesPage() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  await generarRecurrentes(supabase)

  const [{ data: plantillas, error }, { data: proveedores }, catalogos, locales, cuentas, { data: debitos }] = await Promise.all([
    // La vista pide es_admin(): otro rol recibe una lista vacía.
    supabase.from('v_gastos_recurrentes').select('*').order('activo', { ascending: false }).order('nombre'),
    supabase.from('proveedores').select('id, nombre, estado, cuenta, plazo_dias, plazos_cuotas').order('nombre'),
    consultarCatalogosPago(supabase),
    consultarLocales(supabase),
    consultarCuentasGastos(supabase),
    supabase.from('gastos_recurrentes').select('id, cuenta_debito_id'),
  ])

  return (
    <RecurrentesClient
      plantillas={plantillas ?? []}
      error={error != null}
      hoy={hoyISOArgentina()}
      proveedores={proveedores ?? []}
      formasPago={catalogos.formasPago}
      locales={locales}
      cuentas={cuentas}
      debito={{
        cuentas: catalogos.cuentas,
        formas: catalogos.formas,
        porPlantilla: Object.fromEntries((debitos ?? []).map(d => [d.id, d.cuenta_debito_id])),
      }}
    />
  )
}
