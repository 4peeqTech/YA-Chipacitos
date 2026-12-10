import { NextRequest, NextResponse } from 'next/server'
import { createClient as createAdminClient } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'
import { cargarAcceso } from '@/lib/permisos/servidor'
import { puede } from '@/lib/permisos/acceso'
import { createClientTipado } from '@/lib/supabase/server'
import { gastosOculto } from '@/lib/gastosOculto'
import { importarCobrosFudo } from '@/lib/gastos/cobrosFudoSync'

export const dynamic = 'force-dynamic'
export const maxDuration = 60

// POST /api/tesoreria/fudo-cobros
// Lo llama Tesorería › Cuentas: al abrirla ({ alAbrir: true }: solo los locales
// sin importar en los últimos 10 minutos) o con «Actualizar». Solo lee Fudo; la
// RPC fudo_cobros_aplicar es del servidor (service role), así que el permiso se
// mira acá: ver o gestionar tesorería.
export async function POST(req: NextRequest) {
  if (gastosOculto()) return NextResponse.json({ error: 'No encontrado' }, { status: 404 })
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: 'No autorizado' }, { status: 401 })
  const { acceso } = await cargarAcceso()
  if (!acceso || !(acceso.esAdmin || puede(acceso, 'tesoreria.ver') || puede(acceso, 'tesoreria.gestionar'))) {
    return NextResponse.json({ error: 'No autorizado' }, { status: 403 })
  }
  const cuerpo = await req.json().catch(() => ({})) as { alAbrir?: unknown }
  const alAbrir = cuerpo.alAbrir === true
  const admin = createAdminClient<Database>(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!, {
    auth: { persistSession: false, autoRefreshToken: false },
  })
  try {
    const r = await importarCobrosFudo(admin, { origen: alAbrir ? 'pantalla' : 'boton', vencidoMinutos: alAbrir ? 10 : undefined, limiteMs: 45_000 })
    return NextResponse.json(r)
  } catch (e) {
    console.error('[tesoreria] cobros de Fudo:', e)
    return NextResponse.json({ error: 'No pudimos traer los cobros de Fudo. Probá de nuevo en un rato.' }, { status: 500 })
  }
}
