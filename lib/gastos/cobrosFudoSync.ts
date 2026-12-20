// Importación de los cobros de Fudo (G7) → fudo_cobros_dia.
//
// SOLO LECTURA DE FUDO: la misma consulta de /payments que la pestaña Caja de
// Ventas Fudo, con todas las páginas. Se agrega por día y medio (cobrosFudo.ts)
// y fudo_cobros_aplicar reescribe el rango del local. Los locales van de a uno
// (Fudo corta con 429 si se le pide mucho junto) y cada uno queda en el log
// fudo_cobros_sync. Corre solo con GASTOS_FUDO_SYNC=on, como los gastos de Fudo.
import type { SupabaseClient } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'
import { hoyISOArgentina } from '@/lib/fechas'
import { fudoGet, getFudoCredentials, getFudoToken, olvidarFudoToken } from '@/lib/fudo'
import { ESPERA_REINTENTO_MS, filtroDiasArgentina, movimientosDePaginas, type PaginaFudo } from '@/lib/fudoVentas'
import { sincronizacionActiva, type OrigenSync } from './fudoSync'
import { cobrosPorDia, rangoImportacion, type FilaCobroFudo } from './cobrosFudo'
import { comprobanteDeFudo, type ComprobanteFudo } from './comprobantesFudo'

type Cliente = SupabaseClient<Database>

const TAM_PAGINA = 500
const MAX_PAGINAS = 60

/** Los cobros de un local entre dos días de Argentina, agregados. */
export async function leerCobrosFudo(local: string, desde: string, hasta: string): Promise<FilaCobroFudo[]> {
  const cred = await getFudoCredentials(local)
  if (!cred) throw new Error('La sucursal no tiene Fudo conectado.')
  const base = `/payments?fields[paymentMethod]=name&include=paymentMethod&filter[createdAt]=${filtroDiasArgentina(desde, hasta)}`
  let token = await getFudoToken(cred.apiKey, cred.apiSecret)
  const paginas: PaginaFudo[] = []
  for (let n = 1; n <= MAX_PAGINAS; n++) {
    const path = `${base}&page[size]=${TAM_PAGINA}&page[number]=${n}&sort=id`
    let pagina: PaginaFudo
    try {
      pagina = await fudoGet(token, path) as PaginaFudo
    } catch (e) {
      // Un token guardado que Fudo ya no acepta: uno nuevo, una sola vez.
      if (!(e instanceof Error && e.message.includes(' 401'))) throw e
      await olvidarFudoToken(cred.apiKey)
      token = await getFudoToken(cred.apiKey, cred.apiSecret)
      pagina = await fudoGet(token, path) as PaginaFudo
    }
    paginas.push(pagina)
    if ((pagina.data ?? []).length < TAM_PAGINA) return cobrosPorDia(movimientosDePaginas(paginas, local))
  }
  throw new Error(`Más de ${MAX_PAGINAS * TAM_PAGINA} cobros en el período: no se importó.`)
}

/**
 * Las facturas electrónicas de un local entre dos días de Argentina (20-12, IVA de los
 * locales). Solo lectura de Fudo: /commercial-documents, con todas las páginas.
 */
export async function leerComprobantesFudo(local: string, desde: string, hasta: string): Promise<ComprobanteFudo[]> {
  const cred = await getFudoCredentials(local)
  if (!cred) throw new Error('La sucursal no tiene Fudo conectado.')
  const base = `/commercial-documents?filter[createdAt]=${filtroDiasArgentina(desde, hasta)}`
  let token = await getFudoToken(cred.apiKey, cred.apiSecret)
  const filas: ComprobanteFudo[] = []
  for (let n = 1; n <= MAX_PAGINAS; n++) {
    const path = `${base}&page[size]=${TAM_PAGINA}&page[number]=${n}&sort=id`
    let pagina: PaginaFudo
    try {
      pagina = await fudoGet(token, path) as PaginaFudo
    } catch (e) {
      if (!(e instanceof Error && e.message.includes(' 401'))) throw e
      await olvidarFudoToken(cred.apiKey)
      token = await getFudoToken(cred.apiKey, cred.apiSecret)
      pagina = await fudoGet(token, path) as PaginaFudo
    }
    for (const d of pagina.data ?? []) {
      const c = comprobanteDeFudo(d as Parameters<typeof comprobanteDeFudo>[0])
      if (c) filas.push(c)
    }
    if ((pagina.data ?? []).length < TAM_PAGINA) return filas
  }
  throw new Error(`Más de ${MAX_PAGINAS * TAM_PAGINA} comprobantes en el período: no se importaron.`)
}

/** Trae y guarda las facturas de un local. Devuelve cuántas guardó. */
export async function importarComprobantesLocal(supabase: Cliente, local: string, desde: string, hasta: string): Promise<number> {
  let filas: ComprobanteFudo[]
  try {
    filas = await leerComprobantesFudo(local, desde, hasta)
  } catch (e) {
    if (!/429/.test(mensaje(e))) throw e
    await esperar(ESPERA_REINTENTO_MS)
    filas = await leerComprobantesFudo(local, desde, hasta)
  }
  if (filas.length === 0) return 0
  const { data, error } = await supabase.rpc('fudo_comprobantes_aplicar', {
    p_local: local, p_filas: filas as unknown as Database['public']['Functions']['fudo_comprobantes_aplicar']['Args']['p_filas'],
  })
  if (error) throw error
  return Number(data ?? filas.length)
}

export interface ResultadoCobrosLocal {
  local: string
  ok: boolean
  omitido?: boolean
  desde?: string
  hasta?: string
  filas?: number
  error?: string
  /** 20-12: facturas guardadas para la posición de IVA, o por qué no se pudieron traer (no frena los cobros). */
  comprobantes?: number
  errorComprobantes?: string
}

const esperar = (ms: number) => new Promise(r => setTimeout(r, ms))
const mensaje = (e: unknown) => e instanceof Error ? e.message
  : typeof e === 'object' && e && 'message' in e ? String((e as { message: unknown }).message) : 'No respondió'

/**
 * Importa los cobros de cada local con Fudo, de a uno. Con `vencidoMinutos`,
 * solo los que no se importaron en esos minutos (al abrir Tesorería). Con
 * `limiteMs`, deja de empezar locales nuevos pasado ese tiempo (el cron tiene
 * un tiempo máximo); los que quedan se marcan omitidos y van en la próxima.
 * `supabase` tiene que ser el cliente del servidor (service role).
 */
export async function importarCobrosFudo(
  supabase: Cliente,
  { origen, vencidoMinutos, limiteMs }: { origen: OrigenSync; vencidoMinutos?: number; limiteMs?: number },
): Promise<{ activo: boolean; locales: ResultadoCobrosLocal[] }> {
  if (!sincronizacionActiva()) return { activo: false, locales: [] }
  const inicio = Date.now()
  const [{ data: locales, error }, { data: log }] = await Promise.all([
    supabase.from('locales_config').select('sucursal, activo').eq('tiene_fudo', true).order('sucursal'),
    supabase.from('fudo_cobros_sync').select('local, creado_en, ok, hasta').order('creado_en', { ascending: false }).limit(500),
  ])
  if (error) throw error
  const ultimoIntento = new Map<string, number>()
  const ultimoOk = new Map<string, string>()
  for (const l of log ?? []) {
    if (!ultimoIntento.has(l.local)) ultimoIntento.set(l.local, Date.parse(l.creado_en))
    if (l.ok && l.hasta && !ultimoOk.has(l.local)) ultimoOk.set(l.local, l.hasta)
  }

  const hoy = hoyISOArgentina()
  const resultados: ResultadoCobrosLocal[] = []
  for (const { sucursal: local } of (locales ?? []).filter(l => l.activo !== false)) {
    const ult = ultimoIntento.get(local)
    if (vencidoMinutos && ult && Date.now() - ult < vencidoMinutos * 60_000) { resultados.push({ local, ok: true, omitido: true }); continue }
    if (limiteMs && Date.now() - inicio > limiteMs) { resultados.push({ local, ok: true, omitido: true }); continue }
    const { desde, hasta } = rangoImportacion(hoy, ultimoOk.get(local) ?? null)
    try {
      let filas: FilaCobroFudo[]
      try {
        filas = await leerCobrosFudo(local, desde, hasta)
      } catch (e) {
        // Fudo pidió esperar: una sola vez, y si vuelve a pasar se sigue con el próximo.
        if (!/429/.test(mensaje(e))) throw e
        await esperar(ESPERA_REINTENTO_MS)
        filas = await leerCobrosFudo(local, desde, hasta)
      }
      const { data, error: e } = await supabase.rpc('fudo_cobros_aplicar', {
        p_local: local, p_desde: desde, p_hasta: hasta, p_origen: origen,
        p_filas: filas as unknown as Database['public']['Functions']['fudo_cobros_aplicar']['Args']['p_filas'],
      })
      if (e) throw e
      const r: ResultadoCobrosLocal = { local, ok: true, desde, hasta, filas: Number((data as { filas?: number } | null)?.filas ?? filas.length) }
      try {
        r.comprobantes = await importarComprobantesLocal(supabase, local, desde, hasta)
      } catch (ec) {
        r.errorComprobantes = mensaje(ec)
        console.error(`[comprobantes Fudo] ${local}: ${r.errorComprobantes}`)
      }
      resultados.push(r)
    } catch (e) {
      const texto = mensaje(e)
      await supabase.rpc('fudo_cobros_registrar_error', { p_local: local, p_desde: desde, p_hasta: hasta, p_origen: origen, p_error: texto })
      resultados.push({ local, ok: false, desde, hasta, error: texto })
    }
  }
  return { activo: true, locales: resultados }
}
