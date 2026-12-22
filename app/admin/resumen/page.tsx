import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import { mesInicial } from '@/lib/gastos/resumenMes'
import ResumenClient from './ResumenClient'

export const metadata = { title: 'Resumen por local | YA! Chipacitos' }

export default async function ResumenPage() {
  const supabase = await createClientTipado()
  const [periodos, primero] = await Promise.all([
    supabase.from('periodos').select('periodo').eq('estado', 'cerrado'),
    supabase.from('gastos').select('fecha').order('fecha').limit(1).maybeSingle(),
  ])
  if (periodos.error) console.error('[resumen] no se pudieron leer los meses cerrados', periodos.error)
  const hoy = hoyISOArgentina()
  const cerrados = (periodos.data ?? []).map(p => p.periodo)
  return <ResumenClient inicial={mesInicial(cerrados, hoy)} actual={hoy.slice(0, 7)} primero={primero.data?.fecha.slice(0, 7)} cerrados={cerrados} />
}
