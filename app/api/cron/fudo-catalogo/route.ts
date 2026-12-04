import { timingSafeEqual } from 'node:crypto'
import { NextRequest, NextResponse } from 'next/server'
import { resumirCatalogo, traerCatalogos } from '@/lib/nomenclador/fudoCatalogo'
import { mensajeEntorno, verificarEntornoServidor } from '@/lib/entorno'

export const dynamic = 'force-dynamic'
export const maxDuration = 60

// Comparación en tiempo constante (igual que avisos-compras).
function secretCoincide(recibido: string | null, esperado: string): boolean {
  const a = Buffer.from(recibido ?? '')
  const b = Buffer.from(esperado)
  if (a.length !== b.length) {
    timingSafeEqual(b, b)
    return false
  }
  return timingSafeEqual(a, b)
}

// GET /api/cron/fudo-catalogo
// Vercel Cron, una vez por día a las 06:00 (vercel.json). Trae el catálogo de
// productos de Fudo de cada local a fudo_catalogo (Nomenclador v2 · T2), solo
// leyendo Fudo. Si no llega a todos los locales en el tiempo de la función,
// los que faltan quedan pendientes y la próxima corrida empieza por ellos.
export async function GET(request: NextRequest) {
  const secret = process.env.CRON_SECRET
  if (!secret || secret.length < 16) {
    return NextResponse.json({ error: 'Cron sin configurar' }, { status: 503 })
  }
  if (!secretCoincide(request.headers.get('authorization'), `Bearer ${secret}`)) {
    return NextResponse.json({ error: 'No autorizado' }, { status: 401 })
  }

  let entornoOk = false
  let detalle = ''
  try {
    const entorno = verificarEntornoServidor()
    entornoOk = entorno.ok
    detalle = mensajeEntorno(entorno)
  } catch (e) {
    detalle = e instanceof Error ? e.message : String(e)
  }
  if (!entornoOk) return NextResponse.json({ error: detalle }, { status: 503 })

  try {
    const resultado = await traerCatalogos({ limiteMs: 50_000 })
    const texto = resumirCatalogo(resultado)
    console.log('[fudo-catalogo] cron:', texto)
    return NextResponse.json({ texto, ...resultado })
  } catch (e) {
    const error = e instanceof Error ? e.message : String(e)
    console.error('[fudo-catalogo] cron:', error)
    return NextResponse.json({ error }, { status: 500 })
  }
}
