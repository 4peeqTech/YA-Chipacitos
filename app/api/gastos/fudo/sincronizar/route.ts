import { cargarAcceso } from '@/lib/permisos/servidor'
import { puede, puedePantalla } from '@/lib/permisos/acceso'
import { ACCIONES } from '@/lib/permisos/catalogo'
import { NextRequest, NextResponse } from 'next/server'
import { createClientTipado } from '@/lib/supabase/server'
import { sincronizarFudo } from '@/lib/gastos/fudoSync'
import { gastosOculto } from '@/lib/gastosOculto'

export const dynamic = 'force-dynamic'
export const maxDuration = 60

// POST /api/gastos/fudo/sincronizar
// Lo llama la pantalla de Gastos: al abrirla ({ alAbrir: true }: solo las
// sucursales sin sincronizar en los últimos 10 minutos) o con "Actualizar".
// Solo lee Fudo. La RPC que escribe pide admin: a un admin se le aplica sin usuario,
// para que el historial diga «Sincronización de Fudo»; a otro lo sigue rechazando la base.
export async function POST(req: NextRequest) {
  // Con GASTOS_OCULTO la pantalla no existe; el cron sigue con su propio interruptor (GASTOS_FUDO_SYNC).
  if (gastosOculto()) return NextResponse.json({ error: 'No encontrado' }, { status: 404 })
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: 'No autorizado' }, { status: 401 })
  const { acceso } = await cargarAcceso()
  if (!acceso || !(acceso.esAdmin || puede(acceso, ACCIONES.cargarGastos) || puedePantalla(acceso, 'gastos_clasificar'))) return NextResponse.json({ error: 'No autorizado' }, { status: 403 })

  const cuerpo = await req.json().catch(() => ({})) as { alAbrir?: unknown }
  const alAbrir = cuerpo.alAbrir === true
  try {
    const r = await sincronizarFudo(supabase, {
      origen: alAbrir ? 'pantalla' : 'boton', vencidoMinutos: alAbrir ? 10 : undefined,
      sinUsuario: acceso.esAdmin,
    })
    return NextResponse.json(r)
  } catch {
    return NextResponse.json({ error: 'No pudimos actualizar los gastos de Fudo. Probá de nuevo en un rato.' }, { status: 500 })
  }
}
