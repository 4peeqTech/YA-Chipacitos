import { cargarAcceso } from '@/lib/permisos/servidor'
import { puedePantalla } from '@/lib/permisos/acceso'
import { createClient } from '@/lib/supabase/server'
import { NextResponse } from 'next/server'

async function requireAdmin() {
  const supabase = await createClient()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 401 }) }
  const { acceso } = await cargarAcceso()
  if (!acceso || !(acceso.esAdmin || puedePantalla(acceso, 'cajas'))) return { supabase, error: NextResponse.json({ error: 'No autorizado' }, { status: 403 }) }
  return { supabase, error: null }
}

export async function GET() {
  const { supabase, error } = await requireAdmin()
  if (error) return error
  const { data } = await supabase.from('cajas').select('*').order('nombre')
  return NextResponse.json(data ?? [])
}
// Alta, edición y baja: solo por cuentas_guardar (Parámetros › Cuentas). Renombrar
// acá dejaba los pagos con el nombre viejo y fuera del saldo.
