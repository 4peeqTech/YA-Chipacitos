import { redirect } from 'next/navigation'
import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import MesesClient, { type EventoMes, type MesFila } from './MesesClient'

export const metadata = {
  title: 'Cerrar mes | YA! Chipacitos',
  description: 'Los meses cerrados no se tocan: ni gastos, ni pagos, ni cobros. Para corregir algo, se pide que los reabran.',
}

export default async function MesesPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) redirect('/login')

  const params = await searchParams
  const mesPedido = typeof params.mes === 'string' && /^\d{4}-(0[1-9]|1[0-2])$/.test(params.mes) ? params.mes : null

  const [{ data, error }, historial, { data: cierra }, { data: reabre }] = await Promise.all([
    supabase.rpc('periodos_listar'),
    supabase.rpc('periodos_historial'),
    supabase.rpc('_puede_cerrar_mes'),
    supabase.rpc('_puede_reabrir_mes'),
  ])

  return (
    <MesesClient
      meses={(data ?? []) as MesFila[]}
      historial={(historial.data ?? []) as EventoMes[]}
      errorCarga={error ? 'No pudimos traer los meses. Recargá la página.' : null}
      errorHistorial={historial.error && !error ? 'No pudimos traer el historial. Recargá la página.' : null}
      puedeCerrar={cierra === true}
      puedeReabrir={reabre === true}
      hoy={hoyISOArgentina()}
      mesPedido={mesPedido}
    />
  )
}
