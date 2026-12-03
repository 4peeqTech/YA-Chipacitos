import { redirect } from 'next/navigation'
import { createClientTipado } from '@/lib/supabase/server'
import ConexionesClient from './ConexionesClient'

export const metadata = {
  title: 'Conexión Fudo | YA! Chipacitos',
  description: 'Qué locales tienen Fudo y sus claves de la API.',
}

export default async function ConexionFudoPage() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  // La función pide es_admin(): otro rol recibe una lista vacía.
  const [{ data, error }, { data: cuentas }] = await Promise.all([
    supabase.rpc('fudo_conexiones_estado'),
    // Para "Asignar usuario" / "Ver cuenta" (T9): la cuenta de local de cada sucursal.
    supabase.from('locales_config').select('id, sucursal, cuenta_local_id'),
  ])
  if (error) console.error(error)
  const cuentaPor = Object.fromEntries((cuentas ?? []).map(c => [c.sucursal, { id: c.id, cuenta: c.cuenta_local_id }]))
  return <ConexionesClient locales={data ?? []} cuentas={cuentaPor} error={error != null} />
}
