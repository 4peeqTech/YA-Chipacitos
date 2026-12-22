import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import { UNIDAD_MAYORISTA } from '@/lib/gastos/cuentaCorriente'
import { origenDeCompras, type OrigenCompra } from '@/lib/tesoreria/comprasInternas'
import { comparableConPosberry, localesSinCompras, lunesDe, sumarDias } from '@/lib/tesoreria/liquidacion'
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

  const [semana, historial, cuentas, posberry, compras] = await Promise.all([
    supabase.rpc('liquidacion_semana', { p_desde: desde }),
    supabase.rpc('liquidaciones_listar', { p_desde: desde }),
    supabase.rpc('cuentas_resumen'),
    // T10: las facturas de Posberry de la semana, por local vinculado (Tesorería › Clientes).
    supabase.rpc('liquidacion_posberry', { p_desde: desde }),
    // T12: de quién es cada compra de la semana (las mismas que suma liquidacion_semana).
    supabase.from('v_gastos_todos').select('id, local, fecha, monto, fudo_proveedor, proveedor_nombre')
      .eq('uso_gastos', 'compra_interna').neq('estado', 'Anulado').eq('en_espera', false)
      .or('comprobante_tipo.is.null,comprobante_tipo.neq.NC')
      .gte('fecha', desde).lte('fecha', sumarDias(desde, 6)).order('fecha').order('id'),
  ])
  const facturasPosberry: Record<string, FacturaPosberry[]> = {}
  for (const f of posberry.data ?? []) {
    const lista = (facturasPosberry[f.local] ??= [])
    if (f.factura_id) lista.push({ id: f.factura_id, cliente: f.cliente, tipo: f.tipo, punto_venta: f.punto_venta, numero: f.numero, fecha: f.fecha, total: Number(f.total), es_nc: !!f.es_nc })
  }

  // Lo de la churrería y lo de otros locales se liquida, pero no se compara: Posberry no lo tiene.
  const internas = (compras.data ?? []).map(g => ({ id: g.id ?? '', local: g.local, fecha: g.fecha ?? '', monto: Number(g.monto), proveedor: g.proveedor_nombre ?? g.fudo_proveedor }))
  const origenes = origenDeCompras(internas, Object.entries(facturasPosberry).flatMap(([local, fs]) => fs.map(f => ({ ...f, local }))))
  const porLocal: Record<string, { monto: number; origen: OrigenCompra }[]> = {}
  for (const c of internas) if (c.local) (porLocal[c.local] ??= []).push({ monto: c.monto, origen: origenes[c.id] })
  const filas = ((semana.data ?? []) as FilaSemana[]).map(f => ({
    ...f, debia: Number(f.debia), semana: Number(f.semana), a_favor: Number(f.a_favor), a_pagar: Number(f.a_pagar), liquidado: Number(f.liquidado),
    comparable: comparableConPosberry(porLocal[f.local] ?? []),
  }))
  if (compras.error) console.error('[liquidacion] no se pudieron traer las compras de la semana', { desde, error: compras.error })
  // Quien ve Tesorería pero no los gastos recibe la lista vacía, sin error: comparar contra 0 sería un aviso falso.
  const sePuedeComparar = !posberry.error && !compras.error && filas.every(f => f.semana === 0 || !!porLocal[f.local])

  return (
    <LiquidacionClient
      desde={desde}
      estaSemana={estaSemana}
      hoy={hoy}
      filas={filas}
      historial={((historial.data ?? []) as FilaLiquidacion[]).map(l => ({
        ...l, efectivo: Number(l.efectivo), transferencia: Number(l.transferencia), aplicado: Number(l.aplicado),
      }))}
      cuentas={(cuentas.data ?? []) as CuentaResumen[]}
      posberry={sePuedeComparar ? facturasPosberry : null}
      sinCompras={semana.error || posberry.error ? [] : localesSinCompras(filas.map(f => f.local), facturasPosberry, UNIDAD_MAYORISTA)}
      errorCarga={semana.error || historial.error ? 'No pudimos traer la liquidación. Recargá la página.' : null}
    />
  )
}
