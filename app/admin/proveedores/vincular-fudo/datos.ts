import { cache } from 'react'
import { cargarAcceso } from '@/lib/permisos/servidor'
import { puedePantalla } from '@/lib/permisos/acceso'
import { createClientTipado } from '@/lib/supabase/server'

/** La función de la base pide la pantalla Clasificar Fudo. */
export async function puedeVincularFudo(): Promise<boolean> {
  const { acceso } = await cargarAcceso()
  return puedePantalla(acceso, 'gastos_clasificar')
}

/**
 * Los nombres de proveedor que trajo Fudo, una vez por request (la pestaña los cuenta y la página los lista).
 * null si la persona no tiene Clasificar Fudo.
 */
export const cargarNombresFudo = cache(async () => {
  if (!(await puedeVincularFudo())) return null
  const supabase = await createClientTipado()
  const { data, error } = await supabase.rpc('gastos_fudo_proveedores_lista')
  if (error) console.error(error)
  return { nombres: data ?? [], error: error != null }
})
