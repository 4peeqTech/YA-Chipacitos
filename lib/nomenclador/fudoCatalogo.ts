// Trae el catálogo de productos de Fudo de cada local a fudo_catalogo
// (Nomenclador v2 · T2). Solo LEE Fudo: nunca escribe ahí.
//
// Por cada local con Fudo:
//   - producto que no estaba y está activo  → fila nueva, estado 'nuevo'
//   - producto que ya estaba                → nombre, categoría, en_fudo y
//     ultima_vez al día; si cambió de nombre y ya tenía una decisión, la
//     decisión se mantiene y el nombre viejo queda en nombre_anterior
//   - producto que dejó de venir o se desactivó → en_fudo = false (no se borra)
// Un local que falla no frena a los demás: su error queda en
// fudo_catalogo_locales para mostrarlo en la pestaña Fudo.

import { createClient, type SupabaseClient } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'
import { fudoGet, getFudoCredentials, getFudoToken, olvidarFudoToken } from '@/lib/fudo'

type Db = SupabaseClient<Database>

const TAM_PAGINA = 500
/** 20 páginas = 10.000 productos: un local tiene ~130. Es solo un tope. */
const MAX_PAGINAS = 20

export interface ResultadoLocal {
  local: string
  ok: boolean
  productos?: number
  nuevos?: number
  renombrados?: number
  error?: string
}

export interface ResultadoCatalogo {
  locales: ResultadoLocal[]
  /** Locales que no se llegaron a traer por tiempo: los toma la próxima corrida. */
  pendientes: string[]
}

interface ProductoFudo { id: string; nombre: string; activo: boolean; categoria: string | null }

type PaginaProductos = {
  data?: Array<{
    id: string
    attributes?: { name?: string; active?: boolean }
    relationships?: { productCategory?: { data?: { id: string } | null } }
  }>
  included?: Array<{ type: string; id: string; attributes?: { name?: string } }>
}

/** Cliente con service role: fudo_catalogo no tiene escritura para usuarios. */
export function clienteCatalogo(): Db {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY
  if (!url || !key) throw new Error('Falta la configuración del servidor (Supabase).')
  return createClient<Database>(url, key, { auth: { persistSession: false, autoRefreshToken: false } })
}

/** Igual que _fudo_normalizar en la base: minúsculas, sin tildes, un espacio. */
export function normalizarNombreFudo(s: string): string {
  return s.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase().replace(/\s+/g, ' ').trim()
}

/** Texto para Marcos a partir del error de Fudo. */
function mensajeError(e: unknown): string {
  const m = e instanceof Error ? e.message : String(e)
  if (/auth failed: (401|403)|API error (401|403)/.test(m)) return 'Fudo rechazó las claves de este local. Cargalas de nuevo en Conexión Fudo.'
  if (/429|esperar/.test(m)) return 'Fudo pidió esperar un rato. Se vuelve a intentar en la próxima corrida.'
  return 'Fudo no respondió. Se vuelve a intentar en la próxima corrida.'
}

async function leerProductos(local: string): Promise<ProductoFudo[]> {
  const cred = await getFudoCredentials(local)
  if (!cred) throw new Error('SIN_CLAVES')
  let token = await getFudoToken(cred.apiKey, cred.apiSecret)
  const productos: ProductoFudo[] = []
  for (let n = 1; n <= MAX_PAGINAS; n++) {
    // Sin fields[product]: con él Fudo saca la relación con la categoría.
    const path = `/products?include=productCategory&page[size]=${TAM_PAGINA}&page[number]=${n}&sort=id`
    let pagina: PaginaProductos
    try {
      pagina = await fudoGet(token, path) as PaginaProductos
    } catch (e) {
      // Un token guardado que Fudo ya no acepta: se pide otro una vez.
      if (!(e instanceof Error && e.message.includes(' 401'))) throw e
      await olvidarFudoToken(cred.apiKey)
      token = await getFudoToken(cred.apiKey, cred.apiSecret)
      pagina = await fudoGet(token, path) as PaginaProductos
    }
    const categorias = new Map((pagina.included ?? [])
      .filter(i => i.type === 'ProductCategory')
      .map(i => [i.id, i.attributes?.name?.trim() || null]))
    for (const p of pagina.data ?? []) {
      const nombre = p.attributes?.name?.trim()
      if (!nombre) continue
      const cat = p.relationships?.productCategory?.data?.id
      productos.push({ id: String(p.id), nombre, activo: p.attributes?.active !== false, categoria: cat ? categorias.get(cat) ?? null : null })
    }
    if ((pagina.data ?? []).length < TAM_PAGINA) return productos
  }
  throw new Error(`El catálogo tiene más de ${TAM_PAGINA * MAX_PAGINAS} productos.`)
}

async function guardarEstado(db: Db, local: string, datos: Partial<Database['public']['Tables']['fudo_catalogo_locales']['Insert']>) {
  const { error } = await db.from('fudo_catalogo_locales').upsert({ local, ...datos }, { onConflict: 'local' })
  if (error) console.error(`[fudo-catalogo] no se pudo guardar el estado de ${local}:`, error.message)
}

/** Trae y guarda el catálogo de un local. No tira: devuelve el resultado. */
export async function traerCatalogoLocal(db: Db, local: string): Promise<ResultadoLocal> {
  const ahora = new Date().toISOString()
  let productos: ProductoFudo[]
  try {
    productos = await leerProductos(local)
  } catch (e) {
    const error = e instanceof Error && e.message === 'SIN_CLAVES'
      ? 'Faltan las claves de Fudo de este local. Cargalas en Conexión Fudo.'
      : mensajeError(e)
    console.error(`[fudo-catalogo] ${local}:`, e instanceof Error ? e.message : e)
    await guardarEstado(db, local, { ultimo_intento: ahora, ultimo_error: error, pendiente: false })
    return { local, ok: false, error }
  }

  try {
    const { data: existentes, error: errLeer } = await db.from('fudo_catalogo')
      .select('fudo_id, nombre, nombre_anterior, estado').eq('local', local)
    if (errLeer) throw errLeer
    const previas = new Map((existentes ?? []).map(f => [f.fudo_id, f]))
    const vinieron = new Set<string>()

    const nuevas: Database['public']['Tables']['fudo_catalogo']['Insert'][] = []
    const cambios: Database['public']['Tables']['fudo_catalogo']['Insert'][] = []
    let renombrados = 0
    for (const p of productos) {
      vinieron.add(p.id)
      const previa = previas.get(p.id)
      if (!previa) {
        if (p.activo) nuevas.push({ local, fudo_id: p.id, nombre: p.nombre, categoria_fudo: p.categoria, primera_vez: ahora, ultima_vez: ahora })
        continue
      }
      // Un cambio que solo es de mayúsculas, tildes o espacios no cuenta como renombre.
      const otroNombre = normalizarNombreFudo(previa.nombre) !== normalizarNombreFudo(p.nombre)
      const marcar = otroNombre && previa.estado !== 'nuevo'
      if (marcar && !previa.nombre_anterior) renombrados++
      cambios.push({
        local, fudo_id: p.id, nombre: p.nombre, categoria_fudo: p.categoria, en_fudo: p.activo, ultima_vez: ahora,
        nombre_anterior: marcar ? previa.nombre_anterior ?? previa.nombre : previa.nombre_anterior,
      })
    }

    if (nuevas.length) {
      const { error } = await db.from('fudo_catalogo').insert(nuevas)
      if (error) throw error
    }
    if (cambios.length) {
      // Upsert solo con estas columnas: estado, ítem y decisión quedan como estaban.
      const { error } = await db.from('fudo_catalogo').upsert(cambios, { onConflict: 'local,fudo_id' })
      if (error) throw error
    }
    const desaparecidos = [...previas.keys()].filter(id => !vinieron.has(id))
    if (desaparecidos.length) {
      const { error } = await db.from('fudo_catalogo').update({ en_fudo: false }).eq('local', local).in('fudo_id', desaparecidos)
      if (error) throw error
    }

    await guardarEstado(db, local, {
      ultimo_intento: ahora, ultima_ok: ahora, ultimo_error: null, productos: productos.length, pendiente: false,
    })
    return { local, ok: true, productos: productos.length, nuevos: nuevas.length, renombrados }
  } catch (e) {
    console.error(`[fudo-catalogo] ${local}: no se pudo guardar:`, e instanceof Error ? e.message : e)
    const error = 'No se pudo guardar el catálogo. Se vuelve a intentar en la próxima corrida.'
    await guardarEstado(db, local, { ultimo_intento: ahora, ultimo_error: error, pendiente: false })
    return { local, ok: false, error }
  }
}

/**
 * Trae el catálogo de los locales con Fudo (o de los pedidos), empezando por
 * los que hace más que no se traen. Si se acerca al límite de tiempo, deja
 * los que faltan marcados como pendientes para la próxima corrida.
 */
export async function traerCatalogos(opciones: { locales?: string[]; limiteMs?: number } = {}): Promise<ResultadoCatalogo> {
  const db = clienteCatalogo()
  const inicio = Date.now()
  const limite = opciones.limiteMs ?? 50_000

  let consulta = db.from('locales_config').select('sucursal').eq('tiene_fudo', true)
  if (opciones.locales?.length) consulta = consulta.in('sucursal', opciones.locales)
  const { data: conFudo, error } = await consulta
  if (error) throw new Error(`No se pudieron leer los locales: ${error.message}`)
  const { data: estados } = await db.from('fudo_catalogo_locales').select('local, ultima_ok')
  const ultima = new Map((estados ?? []).map(e => [e.local, e.ultima_ok ? Date.parse(e.ultima_ok) : 0]))
  const orden = (conFudo ?? []).map(l => l.sucursal).sort((a, b) => (ultima.get(a) ?? 0) - (ultima.get(b) ?? 0))

  const locales: ResultadoLocal[] = []
  const pendientes: string[] = []
  for (const local of orden) {
    if (Date.now() - inicio > limite) { pendientes.push(local); continue }
    locales.push(await traerCatalogoLocal(db, local))
  }
  for (const local of pendientes) await guardarEstado(db, local, { pendiente: true })
  return { locales, pendientes }
}

/** Una línea para el log y para el aviso de la pantalla. */
export function resumirCatalogo(r: ResultadoCatalogo): string {
  const ok = r.locales.filter(l => l.ok)
  const nuevos = ok.reduce((s, l) => s + (l.nuevos ?? 0), 0)
  const partes = [`${ok.length} de ${r.locales.length + r.pendientes.length} locales al día`, `${nuevos} productos nuevos`]
  const fallaron = r.locales.filter(l => !l.ok).map(l => l.local)
  if (fallaron.length) partes.push(`sin traer: ${fallaron.join(', ')}`)
  if (r.pendientes.length) partes.push(`quedan para la próxima: ${r.pendientes.join(', ')}`)
  return partes.join(' · ')
}
