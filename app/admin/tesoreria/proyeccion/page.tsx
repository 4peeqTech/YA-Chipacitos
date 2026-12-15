import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import { SEMANAS_PROYECCION, sumarDias, type FuenteProyeccion, type TipoFuente } from '@/lib/tesoreria/proyeccion'
import ProyeccionClient from './ProyeccionClient'

export const metadata = {
  title: 'Proyección de fondos | YA! Chipacitos',
  description: 'Lo que hay hoy, lo que entra y lo que vence en las próximas semanas: si alcanza la plata.',
}

type Cliente = Awaited<ReturnType<typeof createClientTipado>>

// PostgREST corta en 1000 filas y solo los vencimientos pueden ser más (la función ordena fijo).
async function traerFuentes(supabase: Cliente, hasta: string) {
  const TANDA = 1000
  const filas = []
  for (let desde = 0; desde < 20 * TANDA; desde += TANDA) {
    const { data, error } = await supabase.rpc('tesoreria_proyeccion_fuentes', { p_hasta: hasta }).range(desde, desde + TANDA - 1)
    if (error) return { filas, error }
    filas.push(...(data ?? []))
    if (!data || data.length < TANDA) break
  }
  return { filas, error: null }
}

export default async function ProyeccionPage() {
  const supabase = await createClientTipado()
  const hoy = hoyISOArgentina()
  const { filas, error } = await traerFuentes(supabase, sumarDias(hoy, SEMANAS_PROYECCION * 7 - 1))

  const fuentes: FuenteProyeccion[] = filas.map(r => ({
    tipo: r.tipo as TipoFuente,
    fecha: r.fecha,
    importe: Number(r.importe),
    descripcion: r.descripcion,
    detalle: r.detalle,
    unidad: r.unidad,
    refId: r.ref_id,
  }))

  return (
    <ProyeccionClient
      fuentes={fuentes}
      hoy={hoy}
      errorCarga={error ? 'No pudimos armar la proyección. Recargá la página.' : null}
    />
  )
}
