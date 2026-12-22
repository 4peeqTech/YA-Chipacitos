import { NextRequest, NextResponse } from 'next/server'
import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import { leerFiltros } from '@/lib/gastos/modelo'
import { encabezadoCsv, filasCsv } from '@/lib/gastos/exportar'
import { argsFiltros } from '../datos'

export const dynamic = 'force-dynamic'
export const maxDuration = 60

const BLOQUE = 1000
/** Tope de seguridad: más de esto no entra en un Excel cómodo; con filtros se baja menos. */
const MAXIMO = 50_000

// GET /admin/gastos/exportar?<los mismos filtros que la lista>
// T7: la lista de Gastos con los filtros aplicados (todas las páginas) como CSV para Excel.
// Permiso: el proxy deja entrar solo a quien ve la pantalla Gastos, y gastos_listar
// devuelve vacío a quien no puede ver gastos (mismo criterio que la lista).
export async function GET(req: NextRequest) {
  const supabase = await createClientTipado()
  const { data: { user } } = await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: 'No autorizado' }, { status: 401 })

  const hoy = hoyISOArgentina()
  const params = Object.fromEntries(req.nextUrl.searchParams.entries())
  const f = leerFiltros(params, hoy)
  const args = argsFiltros(f)

  let csv = encabezadoCsv()
  for (let desde = 0; desde < MAXIMO; desde += BLOQUE) {
    const { data, error } = await supabase.rpc('gastos_listar', args).range(desde, desde + BLOQUE - 1)
    if (error) {
      console.error('Gastos › Descargar: falló gastos_listar', { desde, filtros: f, error })
      return NextResponse.json({ error: 'No pudimos armar el archivo. Probá de nuevo.' }, { status: 500 })
    }
    csv += filasCsv(data ?? [])
    if (!data || data.length < BLOQUE) break
  }

  const nombre = `gastos-${f.desde || 'inicio'}-a-${f.hasta || hoy}.csv`
  return new NextResponse(csv, {
    headers: {
      'Content-Type': 'text/csv; charset=utf-8',
      'Content-Disposition': `attachment; filename="${nombre}"`,
      'Cache-Control': 'no-store',
    },
  })
}
