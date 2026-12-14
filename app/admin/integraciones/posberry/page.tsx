import { redirect } from 'next/navigation'
import { createClientTipado } from '@/lib/supabase/server'
import ConexionPosberryClient, { type ConexionPosberry } from './ConexionPosberryClient'

export const metadata = {
  title: 'Conexión Posberry | YA! Chipacitos',
  description: 'Las claves de la API de Posberry: la del mayorista y las de los locales que venden con Posberry.',
}

export default async function ConexionPosberryPage() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  // La función pide es_admin(): otro rol recibe una lista vacía.
  const [{ data, error }, { data: locales }] = await Promise.all([
    supabase.rpc('posberry_conexiones_estado'),
    supabase.from('locales_config').select('sucursal, orden, activo').order('orden'),
  ])
  if (error) console.error(error)
  return (
    <ConexionPosberryClient
      conexiones={(data ?? []) as ConexionPosberry[]}
      locales={(locales ?? []).filter(l => l.activo !== false).map(l => l.sucursal)}
      respaldoEntorno={Boolean(process.env.POSBERRY_API_KEY && process.env.POSBERRY_API_SECRET)}
      error={error != null}
    />
  )
}
