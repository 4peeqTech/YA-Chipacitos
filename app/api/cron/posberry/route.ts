import { timingSafeEqual } from 'node:crypto'
import { NextRequest, NextResponse } from 'next/server'
import { createClient as createAdminClient } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'
import { credencialesMayorista } from '@/lib/posberry'
import { importarPosberry } from '@/lib/gastos/posberrySync'

export const dynamic = 'force-dynamic'
export const maxDuration = 60

// Comparación en tiempo constante (igual que los otros crons).
function secretCoincide(recibido: string | null, esperado: string): boolean {
  const a = Buffer.from(recibido ?? '')
  const b = Buffer.from(esperado)
  if (a.length !== b.length) {
    timingSafeEqual(b, b)
    return false
  }
  return timingSafeEqual(a, b)
}

// GET /api/cron/posberry
// Vercel Cron, una vez por día (vercel.json): trae de Posberry los clientes y las
// ventas que cambiaron (cuenta corriente de clientes). Sin la clave de Posberry
// configurada no hace nada. La pantalla de Clientes también importa al abrirse.
export async function GET(request: NextRequest) {
  const secret = process.env.CRON_SECRET
  if (!secret || secret.length < 16) {
    return NextResponse.json({ error: 'Cron sin configurar' }, { status: 503 })
  }
  if (!secretCoincide(request.headers.get('authorization'), `Bearer ${secret}`)) {
    return NextResponse.json({ error: 'No autorizado' }, { status: 401 })
  }
  const admin = createAdminClient<Database>(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!, {
    auth: { persistSession: false, autoRefreshToken: false },
  })
  if (!(await credencialesMayorista(admin))) return NextResponse.json({ ok: true, salteado: 'sin conexión de Posberry' })
  try {
    const r = await importarPosberry(admin, { origen: 'cron', limiteMs: 50_000 })
    return NextResponse.json({ ok: true, ...r })
  } catch (e) {
    console.error('[cron posberry]', e)
    return NextResponse.json({ ok: false, error: e instanceof Error ? e.message : String(e) }, { status: 500 })
  }
}
