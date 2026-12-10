import { redirect } from 'next/navigation'
import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import MesesClient, { type MesFila } from './MesesClient'

export const metadata = {
  title: 'Cerrar mes | YA! Chipacitos',
  description: 'Los meses cerrados no se tocan: ni gastos, ni pagos, ni cobros. Se reabren con un motivo.',
}

export default async function MesesPage() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  const [{ data, error }, { data: puede }] = await Promise.all([
    supabase.rpc('periodos_listar'),
    supabase.rpc('tiene_permiso', { p_clave: 'gastos.cerrar_mes' }),
  ])

  return (
    <MesesClient
      meses={(data ?? []) as MesFila[]}
      errorCarga={error ? 'No pudimos traer los meses. Recargá la página.' : null}
      puedeCerrar={puede === true}
      hoy={hoyISOArgentina()}
    />
  )
}
