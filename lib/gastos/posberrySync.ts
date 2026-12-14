// Importa de Posberry los clientes y las ventas del mayorista (cuenta corriente,
// 20261214100000). Solo lee Posberry; escribe en la base con las RPC del
// servidor (service role).
//
// La primera vez trae todo (por id, de a 500); después, lo que cambió desde la
// última importación buena (updatedon). Cada intento queda en posberry_sync.
import type { SupabaseClient } from '@supabase/supabase-js'
import type { Database, Json } from '@/lib/database.types'
import { credencialesMayorista, posberryGet, type CredencialesPosberry } from '@/lib/posberry'
import {
  CAMPOS_CLIENTE, CAMPOS_VENTA, clienteParaAplicar, masNuevo, ventaParaAplicar,
  type ClientePosberry, type VentaPosberry,
} from './posberryMapeo'

type Admin = SupabaseClient<Database>
type Recurso = 'clientes' | 'ventas'

const TANDA = 500
// Margen contra la diferencia de reloj con Posberry al cerrar una importación completa.
const MARGEN_MS = 5 * 60_000

export interface ResultadoPosberry {
  salteado: boolean
  clientes: number
  ventas: number
  completo: boolean
  error: string | null
}

async function ultimoHasta(admin: Admin, recurso: Recurso): Promise<string | null> {
  const { data, error } = await admin.from('posberry_sync').select('hasta')
    .eq('recurso', recurso).eq('ok', true).not('hasta', 'is', null)
    .order('hasta', { ascending: false }).limit(1)
  if (error) throw new Error(`posberry_sync: ${error.message}`)
  return data?.[0]?.hasta ?? null
}

async function aplicarClientes(admin: Admin, filas: ClientePosberry[]): Promise<void> {
  if (!filas.length) return
  const { error } = await admin.rpc('posberry_clientes_aplicar', { p_filas: filas.map(clienteParaAplicar) as unknown as Json })
  if (error) throw new Error(`Clientes: ${error.message}`)
}

async function aplicarVentas(admin: Admin, cred: CredencialesPosberry, filas: VentaPosberry[]): Promise<void> {
  const mapeadas = filas.map(ventaParaAplicar).filter(v => v !== null)
  if (!mapeadas.length) return
  const { data, error } = await admin.rpc('posberry_ventas_aplicar', { p_filas: mapeadas as unknown as Json })
  if (error) throw new Error(`Ventas: ${error.message}`)
  const faltan = ((data as { clientes_faltantes?: string[] } | null)?.clientes_faltantes ?? []).filter(Boolean)
  if (!faltan.length) return
  // Ventas de clientes que todavía no estaban: se traen esos clientes y se reintenta.
  const clientes = await posberryGet<ClientePosberry[]>(cred, 'Clientes', { where: { id: { inq: faltan } }, fields: CAMPOS_CLIENTE })
  await aplicarClientes(admin, clientes)
  const deEsos = mapeadas.filter(v => faltan.includes(v.cliente_posberry_id))
  const r2 = await admin.rpc('posberry_ventas_aplicar', { p_filas: deEsos as unknown as Json })
  if (r2.error) throw new Error(`Ventas: ${r2.error.message}`)
}

async function sincronizar(admin: Admin, cred: CredencialesPosberry, recurso: Recurso, origen: string, vence: number): Promise<{ filas: number; completo: boolean }> {
  const desde = await ultimoHasta(admin, recurso)
  const inicio = new Date(Date.now() - MARGEN_MS).toISOString()
  const ruta = recurso === 'clientes' ? 'Clientes' : 'Ventas'
  const fields = recurso === 'clientes' ? CAMPOS_CLIENTE : CAMPOS_VENTA
  let hasta = desde
  let skip = 0
  let total = 0
  let completo = true
  try {
    for (;;) {
      const filtro = desde
        ? { where: { updatedon: { gt: desde } }, order: 'updatedon ASC', limit: TANDA, skip, fields }
        : { order: 'id ASC', limit: TANDA, skip, fields }
      const filas = await posberryGet<(ClientePosberry & VentaPosberry)[]>(cred, ruta, filtro)
      if (recurso === 'clientes') await aplicarClientes(admin, filas)
      else await aplicarVentas(admin, cred, filas)
      total += filas.length
      if (desde) hasta = masNuevo(hasta, filas)
      if (filas.length < TANDA) break
      skip += TANDA
      if (Date.now() > vence) { completo = false; break }
    }
  } catch (e) {
    const msg = e instanceof Error ? e.message : String(e)
    await admin.rpc('posberry_sync_registrar', { p_recurso: recurso, p_hasta: null as unknown as string, p_filas: total, p_ok: false, p_error: msg, p_origen: origen })
    throw e
  }
  // Una importación completa que se cortó vuelve a empezar la próxima vez.
  const okHasta = desde ? hasta : (completo ? inicio : null)
  await admin.rpc('posberry_sync_registrar', {
    p_recurso: recurso, p_hasta: okHasta as unknown as string, p_filas: total, p_ok: desde ? true : completo,
    p_error: completo ? null as unknown as string : 'Quedó a mitad: sigue en la próxima importación.', p_origen: origen,
  })
  return { filas: total, completo }
}

export async function importarPosberry(
  admin: Admin,
  { origen, vencidoMinutos, limiteMs = 45_000 }: { origen: string; vencidoMinutos?: number; limiteMs?: number },
): Promise<ResultadoPosberry> {
  const vence = Date.now() + limiteMs
  if (vencidoMinutos) {
    const { data } = await admin.from('posberry_sync').select('creado_en').order('creado_en', { ascending: false }).limit(1)
    const ultimo = data?.[0]?.creado_en
    if (ultimo && Date.now() - new Date(ultimo).getTime() < vencidoMinutos * 60_000) {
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
