// Cliente de la API de Posberry (Apps Externas: API Key + API Secret).
// Solo lectura y solo en el servidor: las claves nunca van al navegador.
// Es la API LoopBack que usa la web de Posberry (sin documentación pública):
// filtros estándar (where, order, limit, skip, fields) y /count.
//
// Las claves salen de Integraciones › Conexión Posberry (posberry_conexiones,
// secret en Vault); POSBERRY_API_KEY/SECRET de Vercel quedan de respaldo para
// la conexión del mayorista.
import type { SupabaseClient } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'

const BASE = 'https://api.posberry.com/api/'

export interface CredencialesPosberry {
  apiKey: string
  apiSecret: string
}

export class PosberryError extends Error {
  constructor(public status: number, mensaje: string) {
    super(mensaje)
  }
}

function desdeEntorno(): CredencialesPosberry | null {
  const apiKey = process.env.POSBERRY_API_KEY
  const apiSecret = process.env.POSBERRY_API_SECRET
  return apiKey && apiSecret ? { apiKey, apiSecret } : null
}

/** Las claves del mayorista: la conexión cargada en la app o, si no hay, las variables de entorno. */
export async function credencialesMayorista(admin: SupabaseClient<Database>): Promise<CredencialesPosberry | null> {
  const { data, error } = await admin.rpc('posberry_conexion_leer', { p_uso: 'mayorista' })
  if (error) console.error('[posberry] leer conexión:', error.message)
  const fila = (data ?? [])[0]
  if (fila?.api_key && fila.api_secret) return { apiKey: fila.api_key, apiSecret: fila.api_secret }
  return desdeEntorno()
}

export async function posberryGet<T>(
  cred: CredencialesPosberry,
  ruta: string,
  filtro?: Record<string, unknown>,
  timeoutMs = 30_000,
): Promise<T> {
  const url = new URL(ruta, BASE)
  if (filtro) url.searchParams.set('filter', JSON.stringify(filtro))
  const res = await fetch(url, {
    headers: { 'X-API-Key': cred.apiKey, 'X-API-Secret': cred.apiSecret, Accept: 'application/json' },
    cache: 'no-store',
    signal: AbortSignal.timeout(timeoutMs),
  })
  if (!res.ok) {
    let detalle = ''
    try {
      const j = await res.json() as { error?: { message?: string } }
      detalle = j.error?.message ?? ''
    } catch { /* sin cuerpo */ }
    throw new PosberryError(res.status, `Posberry respondió ${res.status}${detalle ? `: ${detalle}` : ''}`)
  }
  return await res.json() as T
}

/**
 * Prueba un par de claves (lee cuántas ventas hay). true: andan; false: Posberry
 * las rechazó; null: no respondió (se pueden guardar igual y probar después).
 */
export async function probarCredencialesPosberry(cred: CredencialesPosberry): Promise<{ ok: boolean | null; error: string | null }> {
  try {
    await posberryGet<{ count: number }>(cred, 'Ventas/count', undefined, 15_000)
    return { ok: true, error: null }
  } catch (e) {
    if (e instanceof PosberryError && (e.status === 401 || e.status === 403)) return { ok: false, error: e.message }
    return { ok: null, error: e instanceof Error ? e.message : String(e) }
  }
}
