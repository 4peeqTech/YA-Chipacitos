import { NextRequest, NextResponse } from 'next/server'
import { createClient as createAdminClient } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'
import { cargarAcceso } from '@/lib/permisos/servidor'
import { puede } from '@/lib/permisos/acceso'
import { createClientTipado } from '@/lib/supabase/server'
import { gastosOculto } from '@/lib/gastosOculto'
import { credencialesMayorista } from '@/lib/posberry'
import { importarPosberry } from '@/lib/gastos/posberrySync'

export const dynamic = 'force-dynamic'
export const maxDuration = 60

// POST /api/tesoreria/posberry
// Lo llama Tesorería › Clientes: al abrirla ({ alAbrir: true }: solo si no se
// importó en los últimos 10 minutos) o con «Actualizar». Solo lee Posberry; las
// RPC de importación son del servidor, así que el permiso se mira acá.
export async function POST(req: NextRequest) {
  if (gastosOculto()) return NextResponse.json({ error: 'No encontrado' }, { status: 404 })
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: 'No autorizado' }, { status: 401 })
  const { acceso } = await cargarAcceso()
  if (!acceso || !(acceso.esAdmin || puede(acceso, 'tesoreria.ver') || puede(acceso, 'tesoreria.gestionar') || puede(acceso, 'clientes.ver_cc'))) {
    return NextResponse.json({ error: 'No autorizado' }, { status: 403 })
  }
  const cuerpo = await req.json().catch(() => ({})) as { alAbrir?: unknown }
  const alAbrir = cuerpo.alAbrir === true
  const admin = createAdminClient<Database>(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!, {
    auth: { persistSession: false, autoRefreshToken: false },
  })
  if (!(await credencialesMayorista(admin))) {
    return NextResponse.json({ error: 'Falta cargar la conexión del mayorista en Integraciones › Conexión Posberry.' }, { status: 503 })
  }
  try {
    const r = await importarPosberry(admin, { origen: alAbrir ? 'pantalla' : 'boton', vencidoMinutos: alAbrir ? 10 : undefined, limiteMs: 45_000 })
    return NextResponse.json(r)
  } catch (e) {
    console.error('[tesoreria] Posberry:', e)
    return NextResponse.json({ error: 'No pudimos traer las ventas de Posberry. Probá de nuevo en un rato.' }, { status: 500 })
  }
}
