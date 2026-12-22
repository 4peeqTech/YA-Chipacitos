import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import { SEMANAS_PROYECCION, sumarDias, type FuenteProyeccion, type TipoFuente } from '@/lib/tesoreria/proyeccion'
import ProyeccionClient from './ProyeccionClient'

export const metadata = {
  title: 'Proyección de fondos | YA! Chipacitos',
  description: 'Lo que hay hoy, lo que entra y lo que vence en las próximas semanas: si alcanza la plata.',
}

/** Una fila de tesoreria_proyeccion_fuentes, como viene dentro del jsonb de tesoreria_proyeccion. */
interface FilaJson {
  tipo: string
  fecha: string | null
  importe: number | string
  descripcion: string | null
  detalle: string | null
  unidad: string | null
  ref_id: string | null
}

export default async function ProyeccionPage() {
  const supabase = await createClientTipado()
  const hoy = hoyISOArgentina()
  // Una sola llamada: la base devuelve todo en un jsonb (sin el tope de 1000 filas de PostgREST).
  const { data, error } = await supabase.rpc('tesoreria_proyeccion', {
    p_hasta: sumarDias(hoy, SEMANAS_PROYECCION * 7 - 1),
  })

  if (error || !Array.isArray(data)) console.error('[tesoreria] no se pudo armar la proyección', { error, respuesta: typeof data })

  const filas = Array.isArray(data) ? (data as unknown as FilaJson[]) : []
  const fuentes: FuenteProyeccion[] = filas.map(r => ({
    tipo: r.tipo as TipoFuente,
    fecha: r.fecha,
    importe: Number(r.importe),
    descripcion: r.descripcion ?? '',
    detalle: r.detalle,
    unidad: r.unidad,
    refId: r.ref_id,
  }))

  return (
    <ProyeccionClient
      fuentes={fuentes}
      hoy={hoy}
      errorCarga={error || !Array.isArray(data) ? 'No pudimos armar la proyección. Recargá la página.' : null}
    />
  )
}
