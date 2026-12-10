import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import type { ChequeFila } from '@/lib/gastos/cheques'
import ChequesClient, { type CuentaBanco } from './ChequesClient'

export const metadata = {
  title: 'Cheques | YA! Chipacitos',
  description: 'Los cheques que emitimos y los que nos dieron: qué vence, qué hay en cartera y qué pasó con cada uno.',
}

export default async function ChequesPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const supabase = await createClientTipado()
  const params = await searchParams
  const pestana = params.tab === 'terceros' ? 'terceros' : 'propios'

  const [cheques, cuentas] = await Promise.all([
    supabase.from('v_cheques').select('*').order('fecha_cobro').order('created_at').limit(1000),
    supabase.from('cajas').select('id, nombre, unidad, activo').eq('tipo', 'banco').order('nombre'),
  ])

  return (
    <ChequesClient
      cheques={(cheques.data ?? []) as ChequeFila[]}
      errorCarga={cheques.error ? 'No pudimos traer los cheques. Recargá la página.' : null}
      bancos={((cuentas.data ?? []) as CuentaBanco[]).filter(c => c.activo !== false)}
      hoy={hoyISOArgentina()}
      pestanaInicial={pestana}
    />
  )
}
