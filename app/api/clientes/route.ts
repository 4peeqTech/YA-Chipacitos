import { cargarAcceso } from '@/lib/permisos/servidor'
import { puede } from '@/lib/permisos/acceso'
import { ACCIONES } from '@/lib/permisos/catalogo'
import { createClientTipado } from '@/lib/supabase/server'
import { cuitValido, formatearCuit } from '@/lib/cuit'
import { NextRequest, NextResponse } from 'next/server'

// Parámetros › Clientes (Gastos y pagos G2), lo mismo que pide la RLS de clientes:
// leer con «Ver cuentas…» (tesoreria.ver) y cambiar con «Registrar cobros…»
// (tesoreria.gestionar). Admin, todo.
async function requirePermiso(escribir: boolean) {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 401 }) }
  const { acceso } = await cargarAcceso()
  const ok = !!acceso && (acceso.esAdmin || puede(acceso, ACCIONES.gestionarTesoreria) ||
    (!escribir && puede(acceso, ACCIONES.verTesoreria)))
  if (!ok) {
    const error = escribir
      ? 'Para cambiar clientes hace falta el permiso «Registrar cobros, movimientos, ajustes y cheques».'
      : 'Para ver los clientes hace falta el permiso «Ver cuentas, saldos, cheques y cobros». Pedíselo a quien administra los roles.'
    return { supabase, error: NextResponse.json({ error }, { status: 403 }) }
  }
  return { supabase, error: null }
}
const requireGestion = () => requirePermiso(true)

type Fila = { nombre?: string; cuit?: string | null; activo?: boolean; a_revisar?: boolean }

function datos(body: Record<string, unknown>): { ok: true; fila: Fila } | { ok: false; error: string } {
  const fila: Fila = {}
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
  if ('activo' in body) fila.activo = body.activo === true
  if ('a_revisar' in body) fila.a_revisar = body.a_revisar === true
  return { ok: true, fila }
}

function mensaje(e: { code?: string }, accion: string) {
  if (e.code === '23505') return NextResponse.json({ error: 'Ya hay un cliente activo con ese nombre o ese CUIT.' }, { status: 409 })
  if (e.code === '23503') return NextResponse.json({ error: 'Tiene cobros: desactivalo en lugar de borrarlo.' }, { status: 409 })
  console.error(e)
  return NextResponse.json({ error: `No se pudo ${accion} el cliente.` }, { status: 500 })
}

export async function GET() {
  const { supabase, error } = await requirePermiso(false)
  if (error) return error
  const { data } = await supabase.from('clientes').select('*').order('nombre')
  return NextResponse.json(data ?? [])
}
export async function POST(req: NextRequest) {
  const { supabase, error } = await requireGestion()
  if (error) return error
  const d = datos(await req.json())
  if (!d.ok) return NextResponse.json({ error: d.error }, { status: 400 })
  if (!d.fila.nombre) return NextResponse.json({ error: 'El nombre es obligatorio.' }, { status: 400 })
  const { data, error: e } = await supabase.from('clientes').insert({ ...d.fila, nombre: d.fila.nombre }).select().single()
  if (e) return mensaje(e, 'crear')
  return NextResponse.json(data)
}
export async function PATCH(req: NextRequest) {
  const { supabase, error } = await requireGestion()
  if (error) return error
  const { id, ...resto } = await req.json()
  const d = datos(resto)
  if (!d.ok) return NextResponse.json({ error: d.error }, { status: 400 })
  const { data, error: e } = await supabase.from('clientes').update({ ...d.fila, updated_at: new Date().toISOString() }).eq('id', id).select().single()
  if (e) return mensaje(e, 'actualizar')
  return NextResponse.json(data)
}
export async function DELETE(req: NextRequest) {
  const { supabase, error } = await requireGestion()
  if (error) return error
  const { id } = await req.json()
  const { error: e } = await supabase.from('clientes').delete().eq('id', id)
  if (e) return mensaje(e, 'eliminar')
  return NextResponse.json({ ok: true })
}
