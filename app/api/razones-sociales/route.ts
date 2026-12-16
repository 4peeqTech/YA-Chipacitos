import { cargarAcceso } from '@/lib/permisos/servidor'
import { puedePantalla } from '@/lib/permisos/acceso'
import { createClientTipado } from '@/lib/supabase/server'
import { cuitValido, formatearCuit } from '@/lib/cuit'
import { NextRequest, NextResponse } from 'next/server'

// Parámetros › Unidades y razones sociales (Gastos y pagos G2). Solo Admin, como la RLS.
const CONDICIONES = ['RI', 'monotributo', 'exento']

async function requireAdmin() {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 401 }) }
  const { acceso } = await cargarAcceso()
  // 16-12: también quien tiene la pantalla Unidades y razones sociales (rol Administración y Tesorería).
  if (!acceso || !(acceso.esAdmin || puedePantalla(acceso, 'unidades'))) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 403 }) }
  return { supabase, error: null }
}

/** Valida y normaliza lo que viene del formulario. */
function datos(body: Record<string, unknown>): { ok: true; fila: { nombre?: string; cuit?: string | null; condicion_iva?: string; activo?: boolean } } | { ok: false; error: string } {
  const fila: { nombre?: string; cuit?: string | null; condicion_iva?: string; activo?: boolean } = {}
  if ('nombre' in body) {
    const nombre = String(body.nombre ?? '').trim()
    if (!nombre) return { ok: false, error: 'El nombre es obligatorio.' }
    fila.nombre = nombre
  }
  if ('cuit' in body) {
    const cuit = String(body.cuit ?? '').trim()
    if (cuit && !cuitValido(cuit)) return { ok: false, error: `El CUIT ${cuit} no es válido.` }
    fila.cuit = cuit ? formatearCuit(cuit) : null
  }
  if ('condicion_iva' in body) {
    if (!CONDICIONES.includes(String(body.condicion_iva))) return { ok: false, error: 'Elegí la condición frente al IVA.' }
    fila.condicion_iva = String(body.condicion_iva)
  }
  if ('activo' in body) fila.activo = body.activo === true
  return { ok: true, fila }
}

function mensaje(e: { code?: string }, accion: string) {
  if (e.code === '23505') return NextResponse.json({ error: 'Ya hay una razón social con ese nombre.' }, { status: 409 })
  if (e.code === '23503') return NextResponse.json({ error: 'Está en uso: desactivala en lugar de borrarla.' }, { status: 409 })
  console.error(e)
  return NextResponse.json({ error: `No se pudo ${accion} la razón social.` }, { status: 500 })
}

export async function GET() {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const { data } = await supabase.from('razones_sociales').select('*').order('nombre')
  return NextResponse.json(data ?? [])
}
export async function POST(req: NextRequest) {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const d = datos(await req.json())
  if (!d.ok) return NextResponse.json({ error: d.error }, { status: 400 })
  if (!d.fila.nombre) return NextResponse.json({ error: 'El nombre es obligatorio.' }, { status: 400 })
  const { data, error: e } = await supabase.from('razones_sociales').insert({ ...d.fila, nombre: d.fila.nombre }).select().single()
  if (e) return mensaje(e, 'crear')
  return NextResponse.json(data)
}
export async function PATCH(req: NextRequest) {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const { id, ...resto } = await req.json()
  const d = datos(resto)
  if (!d.ok) return NextResponse.json({ error: d.error }, { status: 400 })
  const { data, error: e } = await supabase.from('razones_sociales').update({ ...d.fila, updated_at: new Date().toISOString() }).eq('id', id).select().single()
  if (e) return mensaje(e, 'actualizar')
  return NextResponse.json(data)
}
export async function DELETE(req: NextRequest) {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const { id } = await req.json()
  const { count } = await supabase.from('locales_config').select('id', { count: 'exact', head: true }).eq('razon_social_id', id)
  if (count) return NextResponse.json({ error: 'Hay unidades con esta razón social: desactivala en lugar de borrarla.' }, { status: 409 })
  const { error: e } = await supabase.from('razones_sociales').delete().eq('id', id)
  if (e) return mensaje(e, 'eliminar')
  return NextResponse.json({ ok: true })
}
