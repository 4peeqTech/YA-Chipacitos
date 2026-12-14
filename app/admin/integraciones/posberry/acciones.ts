'use server'

import { refresh } from 'next/cache'
import { z } from 'zod'
import { createClientTipado } from '@/lib/supabase/server'
import { cargarAcceso } from '@/lib/permisos/servidor'
import { ok, fallo, type Resultado } from '@/lib/acciones'
import { probarCredencialesPosberry } from '@/lib/posberry'

// Conexión Posberry (20261214110000): solo Admin. Las claves se prueban contra
// Posberry antes de guardarse; el secret va a Vault y nunca vuelve al navegador.

const Claves = z.object({
  uso: z.enum(['mayorista', 'local']),
  local: z.string().trim().max(80).nullable(),
  apiKey: z.string().trim().min(8).max(200),
  apiSecret: z.string().trim().min(8).max(500),
})

export async function guardarConexionPosberry(entrada: z.input<typeof Claves>): Promise<Resultado<{ probada: boolean | null }>> {
  const p = Claves.safeParse(entrada)
  if (!p.success) return fallo(null, 'Pegá el API Key y el API Secret completos.')
  const d = p.data
  if (d.uso === 'local' && !d.local) return fallo(null, 'Elegí el local.')
  try {
    const { acceso } = await cargarAcceso()
    if (!acceso?.esAdmin) return fallo(null, 'Solo un administrador puede cargar las claves de Posberry.')
    const prueba = await probarCredencialesPosberry({ apiKey: d.apiKey, apiSecret: d.apiSecret })
    if (prueba.ok === false) {
      return fallo(null, 'Posberry rechazó estas claves: no se guardaron. Revisá que estén completas y que sean el API Key y el API Secret de la misma app.')
    }
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('posberry_conexion_guardar', {
      p_uso: d.uso, p_local: d.local ?? '', p_api_key: d.apiKey, p_api_secret: d.apiSecret,
      p_probada_ok: prueba.ok ?? (null as unknown as boolean), p_probada_error: prueba.error ?? (null as unknown as string),
    })
    refresh()
    if (error) return fallo(error, 'No se pudieron guardar las claves.')
    return ok({ probada: prueba.ok })
  } catch (e) {
    return fallo(e, 'No se pudieron guardar las claves.')
  }
}

export async function desconectarPosberry(id: string): Promise<Resultado<null>> {
  if (!z.uuid().safeParse(id).success) return fallo(null, 'No encontramos esa conexión. Recargá la página.')
  try {
    const supabase = await createClientTipado()
    const { error } = await supabase.rpc('posberry_conexion_desconectar', { p_id: id })
    refresh()
    if (error) return fallo(error, 'No se pudo desconectar.')
    return ok(null)
  } catch (e) {
    return fallo(e, 'No se pudo desconectar.')
  }
}
