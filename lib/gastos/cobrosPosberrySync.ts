// Importación de las ventas de los locales con Posberry (16-12) → fudo_cobros_dia.
//
// SOLO LECTURA DE POSBERRY: /Ventas de cada local con sus claves (Integraciones ›
// Conexión Posberry, uso «local»), sumadas por día y medio (cobrosPosberry.ts).
// Reusa lo de Fudo: fudo_cobros_aplicar reescribe el rango del local, propone la
// cuenta de cada medio nuevo, avisa si toca un mes cerrado y deja el log en
// fudo_cobros_sync. Corre en los mismos momentos: al abrir Tesorería › Cuentas,
// con «Actualizar» y en el cron. No depende de GASTOS_FUDO_SYNC.
import type { SupabaseClient } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'
import { hoyISOArgentina } from '@/lib/fechas'
import { posberryGet, type CredencialesPosberry } from '@/lib/posberry'
import type { OrigenSync } from './fudoSync'
import { rangoImportacion } from './cobrosFudo'
import { CAMPOS_VENTA_LOCAL, cobrosPosberryPorDia, limitesUtc, type VentaPosberryLocal } from './cobrosPosberry'
import type { ResultadoCobrosLocal } from './cobrosFudoSync'

type Cliente = SupabaseClient<Database>

const TANDA = 1000
const MAX_TANDAS = 40

const mensaje = (e: unknown) => e instanceof Error ? e.message
  : typeof e === 'object' && e && 'message' in e ? String((e as { message: unknown }).message) : 'No respondió'

/** Las ventas de un local entre dos días de Argentina (inclusive). */
export async function leerVentasPosberryLocal(cred: CredencialesPosberry, desde: string, hasta: string): Promise<VentaPosberryLocal[]> {
  const { gte, lt } = limitesUtc(desde, hasta)
  const ventas: VentaPosberryLocal[] = []
  for (let n = 0; n < MAX_TANDAS; n++) {
    const filas = await posberryGet<VentaPosberryLocal[]>(cred, 'Ventas', {
      where: { and: [{ fdocumento: { gte } }, { fdocumento: { lt } }] },
      fields: CAMPOS_VENTA_LOCAL, order: 'id ASC', limit: TANDA, skip: n * TANDA,
    }, 60_000)
    ventas.push(...filas)
    if (filas.length < TANDA) return ventas
  }
  throw new Error(`Más de ${MAX_TANDAS * TANDA} ventas en el período: no se importó.`)
}

/**
 * Importa las ventas de cada local con Posberry conectado, de a uno. Mismas reglas
 * que importarCobrosFudo: `vencidoMinutos` (al abrir Tesorería) saltea los
 * importados hace poco; `limiteMs` deja de empezar locales nuevos. Con `rango`
 * se importa ese período (la primera carga, de a 62 días como máximo).
 * `supabase` tiene que ser el cliente del servidor (service role).
 */
export async function importarCobrosPosberryLocales(
  supabase: Cliente,
  { origen, vencidoMinutos, limiteMs, rango }: { origen: OrigenSync; vencidoMinutos?: number; limiteMs?: number; rango?: { desde: string; hasta: string } },
): Promise<ResultadoCobrosLocal[]> {
  const inicio = Date.now()
  const { data: conexiones, error } = await supabase.from('posberry_conexiones').select('local').eq('uso', 'local').not('local', 'is', null)
  if (error) throw error
  const locales = [...new Set((conexiones ?? []).map(c => c.local as string))].sort()
  if (locales.length === 0) return []
  const { data: log } = await supabase.from('fudo_cobros_sync').select('local, creado_en, ok, hasta')
    .in('local', locales).order('creado_en', { ascending: false }).limit(200)
  const ultimoIntento = new Map<string, number>()
  const ultimoOk = new Map<string, string>()
  for (const l of log ?? []) {
    if (!ultimoIntento.has(l.local)) ultimoIntento.set(l.local, Date.parse(l.creado_en))
    if (l.ok && l.hasta && !ultimoOk.has(l.local)) ultimoOk.set(l.local, l.hasta)
  }
  const hoy = hoyISOArgentina()
  const resultados: ResultadoCobrosLocal[] = []
  for (const local of locales) {
    const ult = ultimoIntento.get(local)
    if (!rango && vencidoMinutos && ult && Date.now() - ult < vencidoMinutos * 60_000) { resultados.push({ local, ok: true, omitido: true }); continue }
    if (limiteMs && Date.now() - inicio > limiteMs) { resultados.push({ local, ok: true, omitido: true }); continue }
    const { desde, hasta } = rango ?? rangoImportacion(hoy, ultimoOk.get(local) ?? null)
    try {
      const { data: cred, error: eCred } = await supabase.rpc('posberry_conexion_leer', { p_uso: 'local', p_local: local })
      if (eCred) throw eCred
      const fila = (cred ?? [])[0]
      if (!fila?.api_key || !fila.api_secret) throw new Error('Faltan las claves de Posberry de este local.')
      const ventas = await leerVentasPosberryLocal({ apiKey: fila.api_key, apiSecret: fila.api_secret }, desde, hasta)
      const filas = cobrosPosberryPorDia(ventas, desde, hasta)
      const { data, error: e } = await supabase.rpc('fudo_cobros_aplicar', {
        p_local: local, p_desde: desde, p_hasta: hasta, p_origen: origen,
        p_filas: filas as unknown as Database['public']['Functions']['fudo_cobros_aplicar']['Args']['p_filas'],
      })
      if (e) throw e
      resultados.push({ local, ok: true, desde, hasta, filas: Number((data as { filas?: number } | null)?.filas ?? filas.length) })
    } catch (e) {
      const texto = mensaje(e)
      await supabase.rpc('fudo_cobros_registrar_error', { p_local: local, p_desde: desde, p_hasta: hasta, p_origen: origen, p_error: texto })
      resultados.push({ local, ok: false, desde, hasta, error: texto })
    }
  }
  return resultados
}
