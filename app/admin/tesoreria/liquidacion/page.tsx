import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import { lunesDe } from '@/lib/tesoreria/liquidacion'
import type { CuentaResumen } from '../cuentas/tipos'
import LiquidacionClient, { type FacturaPosberry, type FilaLiquidacion, type FilaSemana } from './LiquidacionClient'

export const metadata = {
  title: 'Liquidación semanal | YA! Chipacitos',
  description: 'Lo que cada local le compró a la fábrica y lo que rindió: sus compras quedan pagas y las cajas, al día.',
}

export default async function LiquidacionPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const supabase = await createClientTipado()
  const params = await searchParams
  const hoy = hoyISOArgentina()
  const estaSemana = lunesDe(hoy)
  const pedida = typeof params.desde === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(params.desde) ? lunesDe(params.desde) : estaSemana
  const desde = pedida > estaSemana ? estaSemana : pedida

  const [semana, historial, cuentas, posberry] = await Promise.all([
    supabase.rpc('liquidacion_semana', { p_desde: desde }),
    supabase.rpc('liquidaciones_listar', { p_desde: desde }),
    supabase.rpc('cuentas_resumen'),
    // T10: las facturas de Posberry de la semana, por local vinculado (Tesorería › Clientes).
    supabase.rpc('liquidacion_posberry', { p_desde: desde }),
  ])
  const facturasPosberry: Record<string, FacturaPosberry[]> = {}
  for (const f of posberry.data ?? []) {
    const lista = (facturasPosberry[f.local] ??= [])
    if (f.factura_id) lista.push({ id: f.factura_id, cliente: f.cliente, tipo: f.tipo, punto_venta: f.punto_venta, numero: f.numero, fecha: f.fecha, total: Number(f.total), es_nc: !!f.es_nc })
  }

  return (
    <LiquidacionClient
      desde={desde}
      estaSemana={estaSemana}
      hoy={hoy}
      filas={((semana.data ?? []) as FilaSemana[]).map(f => ({
        ...f, debia: Number(f.debia), semana: Number(f.semana), a_favor: Number(f.a_favor), a_pagar: Number(f.a_pagar), liquidado: Number(f.liquidado),
      }))}
      historial={((historial.data ?? []) as FilaLiquidacion[]).map(l => ({
        ...l, efectivo: Number(l.efectivo), transferencia: Number(l.transferencia), aplicado: Number(l.aplicado),
      }))}
      cuentas={(cuentas.data ?? []) as CuentaResumen[]}
      posberry={posberry.error ? null : facturasPosberry}
      errorCarga={semana.error || historial.error ? 'No pudimos traer la liquidación. Recargá la página.' : null}
    />
  )
}
