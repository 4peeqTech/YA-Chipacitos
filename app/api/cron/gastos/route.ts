import { timingSafeEqual } from 'node:crypto'
import { NextRequest, NextResponse } from 'next/server'
import { createClient as createAdminClient } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'
import { mensajeEntorno, verificarEntornoServidor } from '@/lib/entorno'
import { sincronizarFudo } from '@/lib/gastos/fudoSync'
import { importarCobrosFudo } from '@/lib/gastos/cobrosFudoSync'

export const dynamic = 'force-dynamic'
export const maxDuration = 60

// Comparación en tiempo constante (igual que avisos-compras).
function secretCoincide(recibido: string | null, esperado: string): boolean {
  const a = Buffer.from(recibido ?? '')
  const b = Buffer.from(esperado)
  if (a.length !== b.length) {
    timingSafeEqual(b, b)
    return false
  }
  return timingSafeEqual(a, b)
}

// GET /api/cron/gastos
// Vercel Cron, una vez por día (vercel.json):
//   1. crea los gastos que se repiten que ya tocan (siempre);
//   2. trae los gastos de Fudo de cada sucursal (solo lee Fudo, y solo con
//      GASTOS_FUDO_SYNC=on: en producción no corre aunque el código llegue);
//   3. trae los cobros de Fudo de los últimos 7 días (G7), con el mismo interruptor.
export async function GET(request: NextRequest) {
  const secret = process.env.CRON_SECRET
  if (!secret || secret.length < 16) {
    return NextResponse.json({ error: 'Cron sin configurar' }, { status: 503 })
  }
  if (!secretCoincide(request.headers.get('authorization'), `Bearer ${secret}`)) {
    return NextResponse.json({ error: 'No autorizado' }, { status: 401 })
  }

  let entornoOk = false
  let detalle = ''
  try {
    const entorno = verificarEntornoServidor()
    entornoOk = entorno.ok
    detalle = mensajeEntorno(entorno)
  } catch (e) {
    detalle = e instanceof Error ? e.message : String(e)
  }
  if (!entornoOk) return NextResponse.json({ error: detalle }, { status: 503 })

  const supabase = createAdminClient<Database>(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.SUPABASE_SERVICE_ROLE_KEY!,
    { auth: { persistSession: false, autoRefreshToken: false } },
  )
  const { data: recurrentes, error: errorRecurrentes } = await supabase.rpc('gastos_generar_recurrentes', {})
  if (errorRecurrentes) console.error('[gastos] cron: no se generaron los que se repiten:', errorRecurrentes.message)
  const inicio = Date.now()
  let fudo: Awaited<ReturnType<typeof sincronizarFudo>> | null = null
  let errorFudo = false
  try {
    fudo = await sincronizarFudo(supabase, { origen: 'cron' })
  } catch (e) {
    errorFudo = true
    console.error('[gastos] cron: falló la sincronización con Fudo:', e)
  }
  let cobros: Awaited<ReturnType<typeof importarCobrosFudo>> | null = null
  try {
    // Lo que quede del tiempo máximo (60 s), con margen: los locales que no entran van mañana.
    cobros = await importarCobrosFudo(supabase, { origen: 'cron', limiteMs: Math.max(5_000, 50_000 - (Date.now() - inicio)) })
  } catch (e) {
    errorFudo = true
    console.error('[gastos] cron: fallaron los cobros de Fudo:', e)
  }
  console.log('[gastos] cron:', JSON.stringify({ recurrentes, fudo, cobros }))
  return NextResponse.json({ recurrentes, fudo, cobros }, { status: errorRecurrentes || errorFudo ? 500 : 200 })
}
