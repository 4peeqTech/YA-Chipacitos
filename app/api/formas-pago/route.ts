import { cargarAcceso } from '@/lib/permisos/servidor'
import { puedePantalla } from '@/lib/permisos/acceso'
import { createClient } from '@/lib/supabase/server'
import { TIPOS_FORMA, type TipoForma } from '@/lib/gastos/formas'
import { NextRequest, NextResponse } from 'next/server'

async function requireAdmin() {
  const supabase = await createClient()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 401 }) }
  const { acceso } = await cargarAcceso()
  if (!acceso || !(acceso.esAdmin || puedePantalla(acceso, 'formas_pago'))) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 403 }) }
  return { supabase, error: null }
}

const esTipo = (t: unknown): t is TipoForma => typeof t === 'string' && t in TIPOS_FORMA

// Los gastos y los pagos guardan la forma por su nombre (texto, sin FK) y el
// saldo de las cuentas lee el tipo actual de la forma: una forma usada no se
// renombra, no cambia de tipo ni se borra, o cambiaría el saldo de meses atrás.
async function enUso(supabase: Awaited<ReturnType<typeof createClient>>, nombre: string): Promise<boolean> {
  const [g, p] = await Promise.all([
    supabase.from('gastos').select('id', { count: 'exact', head: true }).eq('forma_pago', nombre),
    supabase.from('pagos').select('id', { count: 'exact', head: true }).eq('forma_pago', nombre),
  ])
  return (g.count ?? 0) + (p.count ?? 0) > 0
}

export async function GET() {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const { data } = await supabase.from('formas_pago').select('*').order('nombre')
  return NextResponse.json(data ?? [])
}
export async function POST(req: NextRequest) {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const { nombre, tipo } = await req.json()
  if (!esTipo(tipo)) return NextResponse.json({ error: 'Elegí el tipo de la forma de pago.' }, { status: 400 })
  const { data, error: e } = await supabase.from('formas_pago').insert({ nombre, tipo }).select().single()
  if (e) { console.error(e); return NextResponse.json({ error: 'No se pudo crear la forma de pago' }, { status: 500 }) }
  return NextResponse.json(data)
}
export async function PATCH(req: NextRequest) {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const { id, nombre, activo, tipo } = await req.json()
  if (tipo !== undefined && !esTipo(tipo)) return NextResponse.json({ error: 'Elegí el tipo de la forma de pago.' }, { status: 400 })
  const { data: actual } = await supabase.from('formas_pago').select('nombre, tipo').eq('id', id).single()
  if (!actual) return NextResponse.json({ error: 'No encontramos esa forma de pago' }, { status: 404 })
  if (tipo !== undefined && tipo !== actual.tipo && await enUso(supabase, actual.nombre)) {
    return NextResponse.json({ error: `«${actual.nombre}» ya se usó en gastos o pagos: no se puede cambiar su tipo, porque cambiaría el saldo de las cuentas. Desactivala y creá otra.` }, { status: 409 })
  }
  if (typeof nombre === 'string' && nombre !== actual.nombre && await enUso(supabase, actual.nombre)) {
    return NextResponse.json({ error: `«${actual.nombre}» ya se usó en gastos o pagos: no se puede renombrar. Desactivala y creá otra.` }, { status: 409 })
  }
  const cambios: Record<string, unknown> = {}
  if (typeof nombre === 'string') cambios.nombre = nombre
  if (typeof activo === 'boolean') cambios.activo = activo
  if (tipo !== undefined) cambios.tipo = tipo
  const { data, error: e } = await supabase.from('formas_pago').update(cambios).eq('id', id).select().single()
  if (e) { console.error(e); return NextResponse.json({ error: 'No se pudo actualizar la forma de pago' }, { status: 500 }) }
  return NextResponse.json(data)
}
export async function DELETE(req: NextRequest) {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const { id } = await req.json()
  const { data: actual } = await supabase.from('formas_pago').select('nombre').eq('id', id).single()
  if (actual && await enUso(supabase, actual.nombre)) {
    return NextResponse.json({ error: `«${actual.nombre}» ya se usó en gastos o pagos: no se puede eliminar. Desactivala.` }, { status: 409 })
  }
  const { error: e } = await supabase.from('formas_pago').delete().eq('id', id)
  if (e) { console.error(e); return NextResponse.json({ error: 'No se pudo eliminar la forma de pago' }, { status: 500 }) }
  return NextResponse.json({ ok: true })
}
