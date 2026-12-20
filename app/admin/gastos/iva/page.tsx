import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import { UNIDAD_MAYORISTA } from '@/lib/gastos/cuentaCorriente'
import { posicionIva, type FilaIva } from '@/lib/gastos/iva'
import IvaClient from './IvaClient'

export const metadata = {
  title: 'Posición de IVA | YA! Chipacitos',
  description: 'IVA de las compras contra IVA de las ventas del mayorista y de los locales, por razón social y mes.',
}

export default async function IvaPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const supabase = await createClientTipado()
  const params = await searchParams
  const mesHoy = hoyISOArgentina().slice(0, 7)
  const pedido = typeof params.mes === 'string' && /^\d{4}-(0[1-9]|1[0-2])$/.test(params.mes) ? params.mes : mesHoy
  const mes = pedido > mesHoy ? mesHoy : pedido

  // PostgREST corta en 1000 filas: un mes con muchas ventas se trae en tandas (la función ordena fijo).
  const TANDA = 1000
  const datos = []
  let error: unknown = null
  for (let desde = 0; desde < 20 * TANDA; desde += TANDA) {
    const r = await supabase.rpc('gastos_posicion_iva', { p_mes: mes, p_unidad_mayorista: UNIDAD_MAYORISTA }).range(desde, desde + TANDA - 1)
    if (r.error) { error = r.error; break }
    datos.push(...(r.data ?? []))
    if (!r.data || r.data.length < TANDA) break
  }
  const filas: FilaIva[] = datos.map(r => ({
    lado: r.lado === 'debito' ? 'debito' : 'credito',
    razonSocialId: r.razon_social_id,
    razonSocial: r.razon_social,
    condicionIva: r.condicion_iva,
    documentoId: r.documento_id,
    fecha: r.fecha,
    tipo: r.tipo,
    numero: r.numero,
    contraparte: r.contraparte,
    unidad: r.unidad,
    neto: r.neto == null ? null : Number(r.neto),
    iva: Number(r.iva ?? 0),
    percepcion: Number(r.percepcion ?? 0),
    total: Number(r.total ?? 0),
    cantidad: Number(r.cantidad ?? 1),
  }))

  return (
    <IvaClient
      mes={mes}
      mesHoy={mesHoy}
      razones={posicionIva(filas)}
      errorCarga={error ? 'No pudimos traer los comprobantes del mes. Recargá la página.' : null}
    />
  )
}
