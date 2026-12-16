import { cargarAcceso } from '@/lib/permisos/servidor'
import { puedePantalla } from '@/lib/permisos/acceso'
import { createClientTipado } from '@/lib/supabase/server'
import { NextRequest, NextResponse } from 'next/server'

// Parámetros › Unidades y razones sociales (Gastos y pagos G2): tipo y razón social
// de cada unidad de locales_config. El nombre no se cambia acá (lo usan Fudo,
// gastos y pedidos). Solo Admin, como la RLS.
const TIPOS = ['local', 'fabrica', 'deposito', 'churreria', 'administracion']

async function requireAdmin() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 401 }) }
  const { acceso } = await cargarAcceso()
  // 16-12: también quien tiene la pantalla Unidades y razones sociales (rol Administración y Tesorería).
  if (!acceso || !(acceso.esAdmin || puedePantalla(acceso, 'unidades'))) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 403 }) }
  return { supabase, error: null }
}

export async function GET() {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const [{ data: unidades }, { data: razones }] = await Promise.all([
    supabase.from('locales_config').select('id, sucursal, activo, orden, tipo, razon_social_id, cuenta_local_id').order('orden'),
    supabase.from('razones_sociales').select('id, nombre, condicion_iva, activo').order('nombre'),
  ])
  return NextResponse.json({ unidades: unidades ?? [], razones: razones ?? [] })
}

export async function PATCH(req: NextRequest) {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const body = await req.json() as { id?: string; tipo?: string; razon_social_id?: string | null }
  if (!body.id) return NextResponse.json({ error: 'Falta la unidad.' }, { status: 400 })
  const cambios: { tipo?: string; razon_social_id?: string | null } = {}
  if (body.tipo !== undefined) {
    if (!TIPOS.includes(body.tipo)) return NextResponse.json({ error: 'Ese tipo de unidad no existe.' }, { status: 400 })
    const { data: actual } = await supabase.from('locales_config').select('cuenta_local_id').eq('id', body.id).maybeSingle()
    if (actual?.cuenta_local_id && body.tipo !== 'local') {
      return NextResponse.json({ error: 'Esta unidad tiene una cuenta de local: tiene que seguir siendo un local.' }, { status: 409 })
    }
    cambios.tipo = body.tipo
  }
  if (body.razon_social_id !== undefined) cambios.razon_social_id = body.razon_social_id || null
  const { data, error: e } = await supabase.from('locales_config').update(cambios).eq('id', body.id).select('id, tipo, razon_social_id').single()
  if (e) { console.error(e); return NextResponse.json({ error: 'No se pudo guardar la unidad.' }, { status: 500 }) }
  return NextResponse.json(data)
}
