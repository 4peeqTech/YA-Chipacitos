// Importa de Posberry los clientes y las ventas del mayorista (cuenta corriente,
// 20261214100000). Solo lee Posberry; escribe en la base con las RPC del
// servidor (service role).
//
// - La primera vez trae todo, por id (cursor). Si se corta por tiempo, la próxima
//   corrida sigue desde ese id (no vuelve a empezar).
// - Después trae lo que cambió desde la última fecha de modificación, inclusive
//   (las filas del borde se repiten; la importación no duplica).
// - Cada corrida queda en posberry_sync; una cortada por tiempo queda «parcial»
//   (no es un error).
import type { SupabaseClient } from '@supabase/supabase-js'
import type { Database, Json } from '@/lib/database.types'
import { credencialesMayorista, posberryGet, type CredencialesPosberry } from '@/lib/posberry'
import {
  CAMPOS_CLIENTE, CAMPOS_VENTA, clienteParaAplicar, filtroIncremental, masNuevo, ventaParaAplicar,
  type ClientePosberry, type VentaPosberry,
} from './posberryMapeo'

type Admin = SupabaseClient<Database>
type Recurso = 'clientes' | 'ventas'

const TANDA = 500
// Margen contra la diferencia de reloj con Posberry al empezar una importación completa.
const MARGEN_MS = 5 * 60_000

export interface ResultadoPosberry {
  salteado: boolean
  clientes: number
  ventas: number
  completo: boolean
  error: string | null
}

interface Estado {
  hasta: string | null
  cursorId: string | null
  completaEnCurso: boolean
}

/** Dónde quedó la última corrida buena de un recurso. */
async function estado(admin: Admin, recurso: Recurso): Promise<Estado | null> {
  const { data, error } = await admin.from('posberry_sync').select('hasta, cursor_id, completa_en_curso')
    .eq('recurso', recurso).eq('ok', true).order('creado_en', { ascending: false }).limit(1)
  if (error) throw new Error(`posberry_sync: ${error.message}`)
  const f = data?.[0]
  // La base devuelve «…+00:00» y Posberry «…Z»: se normaliza para comparar como texto.
  return f ? { hasta: f.hasta ? new Date(f.hasta).toISOString() : null, cursorId: f.cursor_id, completaEnCurso: f.completa_en_curso } : null
}

async function registrar(admin: Admin, recurso: Recurso, origen: string, r: {
  hasta: string | null; cursorId: string | null; completaEnCurso: boolean; filas: number; ok: boolean; parcial: boolean; error: string | null
}) {
  await admin.rpc('posberry_sync_registrar', {
    p_recurso: recurso, p_hasta: r.hasta as string, p_filas: r.filas, p_ok: r.ok, p_error: r.error as string, p_origen: origen,
    p_cursor_id: r.cursorId as string, p_completa_en_curso: r.completaEnCurso, p_parcial: r.parcial,
  })
}

async function aplicarClientes(admin: Admin, filas: ReturnType<typeof clienteParaAplicar>[]): Promise<void> {
  if (!filas.length) return
  const { error } = await admin.rpc('posberry_clientes_aplicar', { p_filas: filas as unknown as Json })
  if (error) throw new Error(`Clientes: ${error.message}`)
}

async function aplicarVentas(admin: Admin, cred: CredencialesPosberry, filas: VentaPosberry[]): Promise<void> {
  const mapeadas = filas.map(ventaParaAplicar).filter(v => v !== null)
  if (!mapeadas.length) return
  const { data, error } = await admin.rpc('posberry_ventas_aplicar', { p_filas: mapeadas as unknown as Json })
  if (error) throw new Error(`Ventas: ${error.message}`)
  const faltan = ((data as { clientes_faltantes?: string[] } | null)?.clientes_faltantes ?? []).filter(Boolean)
  if (!faltan.length) return
  // Ventas de clientes que todavía no estaban: se traen esos clientes. Si Posberry
  // no devuelve alguno, se crea con un nombre provisorio para no perder la factura
  // (cuando aparezca, se completa solo: se une por el id de Posberry).
  const clientes = await posberryGet<ClientePosberry[]>(cred, 'Clientes', { where: { id: { inq: faltan } }, fields: CAMPOS_CLIENTE })
  const encontrados = new Set(clientes.map(c => c.id))
  await aplicarClientes(admin, [
    ...clientes.map(clienteParaAplicar),
    ...faltan.filter(id => !encontrados.has(id)).map(id => clienteParaAplicar({ id, srazonsocial: `Cliente de Posberry ${id.slice(0, 8)}`, bactivo: 'T' })),
  ])
  const deEsos = mapeadas.filter(v => faltan.includes(v.cliente_posberry_id))
  const r2 = await admin.rpc('posberry_ventas_aplicar', { p_filas: deEsos as unknown as Json })
  if (r2.error) throw new Error(`Ventas: ${r2.error.message}`)
}

async function aplicar(admin: Admin, cred: CredencialesPosberry, recurso: Recurso, filas: (ClientePosberry & VentaPosberry)[]) {
  if (recurso === 'clientes') await aplicarClientes(admin, filas.map(clienteParaAplicar))
  else await aplicarVentas(admin, cred, filas)
}

async function sincronizar(admin: Admin, cred: CredencialesPosberry, recurso: Recurso, origen: string, vence: number): Promise<{ filas: number; completo: boolean }> {
  const prev = await estado(admin, recurso)
  const ruta = recurso === 'clientes' ? 'Clientes' : 'Ventas'
  const fields = recurso === 'clientes' ? CAMPOS_CLIENTE : CAMPOS_VENTA
  const completa = !prev || prev.completaEnCurso
  let total = 0
  let completo = true
  // Completa: hasta = cuándo empezó (para la incremental de después); cursor = último id.
  // Incremental: hasta = la última fecha de modificación vista.
  let hasta = completa ? (prev?.hasta ?? new Date(Date.now() - MARGEN_MS).toISOString()) : prev!.hasta
  let cursorId = completa ? (prev?.cursorId ?? null) : null
  let skip = 0
  try {
    for (;;) {
      const filtro = completa
        ? { ...(cursorId ? { where: { id: { gt: cursorId } } } : {}), order: 'id ASC', limit: TANDA, fields }
        : { where: filtroIncremental(hasta!), order: ['updatedon ASC', 'id ASC'], limit: TANDA, skip, fields }
      const filas = await posberryGet<(ClientePosberry & VentaPosberry)[]>(cred, ruta, filtro)
      await aplicar(admin, cred, recurso, filas)
      total += filas.length
      if (filas.length < TANDA) break
      if (completa) {
        cursorId = filas[filas.length - 1].id
      } else {
        const nuevo = masNuevo(hasta, filas)
        // Una tanda entera con la misma fecha: se avanza con skip dentro de esa fecha.
        if (nuevo === hasta) skip += TANDA
        else { hasta = nuevo; skip = 0 }
      }
      if (Date.now() > vence) { completo = false; break }
    }
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e)
    await registrar(admin, recurso, origen, { hasta: null, cursorId: null, completaEnCurso: false, filas: total, ok: false, parcial: false, error: msg })
    throw e
  }
  if (completa) {
    await registrar(admin, recurso, origen, {
      hasta, cursorId: completo ? null : cursorId, completaEnCurso: !completo, filas: total, ok: true, parcial: !completo, error: null,
    })
  } else {
    await registrar(admin, recurso, origen, { hasta, cursorId: null, completaEnCurso: false, filas: total, ok: true, parcial: !completo, error: null })
  }
  return { filas: total, completo }
}

export async function importarPosberry(
  admin: Admin,
  { origen, vencidoMinutos, limiteMs = 45_000 }: { origen: string; vencidoMinutos?: number; limiteMs?: number },
): Promise<ResultadoPosberry> {
  const vence = Date.now() + limiteMs
  if (vencidoMinutos) {
    const { data } = await admin.from('posberry_sync').select('creado_en, parcial').order('creado_en', { ascending: false }).limit(1)
    const ultimo = data?.[0]
    // Si la última quedó a mitad, se sigue enseguida.
    if (ultimo && !ultimo.parcial && Date.now() - new Date(ultimo.creado_en).getTime() < vencidoMinutos * 60_000) {
      return { salteado: true, clientes: 0, ventas: 0, completo: true, error: null }
    }
  }
  const cred = await credencialesMayorista(admin)
  if (!cred) throw new Error('Falta cargar la conexión del mayorista en Integraciones › Conexión Posberry.')
  const c = await sincronizar(admin, cred, 'clientes', origen, vence)
  const v = c.completo
    ? await sincronizar(admin, cred, 'ventas', origen, vence)
    : { filas: 0, completo: false }
  return { salteado: false, clientes: c.filas, ventas: v.filas, completo: c.completo && v.completo, error: null }
}
