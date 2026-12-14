// Cliente de la API de Posberry (Apps Externas › «Sistema de Gestion Ya!»).
// Solo lectura y solo en el servidor: la key y el secret nunca van al navegador.
// Es la API LoopBack que usa la web de Posberry (sin documentación pública):
// filtros estándar (where, order, limit, skip, fields) y /count.

const BASE = 'https://api.posberry.com/api/'

export function posberryConfigurado(): boolean {
  return Boolean(process.env.POSBERRY_API_KEY && process.env.POSBERRY_API_SECRET)
}

export class PosberryError extends Error {
  constructor(public status: number, mensaje: string) {
    super(mensaje)
  }
}

export async function posberryGet<T>(ruta: string, filtro?: Record<string, unknown>, timeoutMs = 30_000): Promise<T> {
  const key = process.env.POSBERRY_API_KEY
  const secret = process.env.POSBERRY_API_SECRET
  if (!key || !secret) throw new PosberryError(0, 'Falta configurar la clave de Posberry (POSBERRY_API_KEY y POSBERRY_API_SECRET).')
  const url = new URL(ruta, BASE)
  if (filtro) url.searchParams.set('filter', JSON.stringify(filtro))
  const res = await fetch(url, {
    headers: { 'X-API-Key': key, 'X-API-Secret': secret, Accept: 'application/json' },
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
