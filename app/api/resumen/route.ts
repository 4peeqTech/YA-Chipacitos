import { NextRequest, NextResponse } from 'next/server'
import { createClient } from '@/lib/supabase/server'
import { UNIDAD_MAYORISTA } from '@/lib/gastos/cuentaCorriente'
import { sumarVentasMayorista, type FacturaVentaResumen } from '@/lib/ventasMayorista'

// GET /api/resumen?desde=&hasta=
// Los gastos de cada local en el período, por categoría, y si el local usa
// Fudo. Las ventas (17-11) salen de Fudo: la pantalla las pide local por local
// a /api/fudo/ventas. Antes salían de Posberry, que es lo que la fábrica le
// vende a cada local, no lo que vende el local. Desde el 21-12 eso se muestra
// como venta de YA! FABRICA, con lo vendido a los locales aparte.
export async function GET(req: NextRequest) {
  const { searchParams } = new URL(req.url)
  const desde = searchParams.get('desde')
  const hasta = searchParams.get('hasta')

  const supabase = await createClient()

  // G3: el gasto de cada unidad es su costo (sin IVA si es RI, repartido entre
  // unidades, la NC resta). La vista ya deja afuera los anulados. De a 1000 filas:
  // un mes puede tener más.
  async function gastosDelPeriodo() {
    const filas: { unidad: string | null; categoria: string | null; uso_gastos: string | null; costo: number | null }[] = []
    for (let desdeFila = 0; ; desdeFila += 1000) {
      let q = supabase.from('v_gastos_costo_unidad').select('unidad, categoria, uso_gastos, costo').order('gasto_id')
      // Por período (16-12): el mes al que se imputa cada gasto, no la fecha de la factura.
      if (desde) q = q.gte('periodo', desde.slice(0, 7))
      if (hasta) q = q.lte('periodo', hasta.slice(0, 7))
      const { data, error } = await q.range(desdeFila, desdeFila + 999)
      if (error) return { data: null, error }
      filas.push(...(data ?? []))
      if ((data ?? []).length < 1000) return { data: filas, error: null }
    }
  }

  // Las ventas de los locales con Posberry (16-12) ya están guardadas por día y medio.
  // Sin permiso de Tesorería la tabla no devuelve nada y el local se ve como sin ventas.
  async function ventasPosberry() {
    const filas: { local: string; medio: string; importe: number }[] = []
    for (let desdeFila = 0; ; desdeFila += 1000) {
      let q = supabase.from('fudo_cobros_dia').select('local, medio, importe').eq('caja_fudo', 'Posberry').order('id')
      if (desde) q = q.gte('fecha', desde)
      if (hasta) q = q.lte('fecha', hasta)
      const { data, error } = await q.range(desdeFila, desdeFila + 999)
      if (error) return filas
      filas.push(...(data ?? []).map(f => ({ local: f.local, medio: f.medio, importe: Number(f.importe) })))
      if ((data ?? []).length < 1000) return filas
    }
  }

  // Las ventas del mayorista (21-12): todas las facturas de venta de Posberry, que se importan
  // para la cuenta corriente de clientes. Sin permiso de ver esa cuenta corriente la tabla no
  // devuelve nada y la fábrica se ve como sin ventas.
  async function facturasMayorista() {
    const filas: FacturaVentaResumen[] = []
    for (let desdeFila = 0; ; desdeFila += 1000) {
      let q = supabase.from('facturas_venta').select('total, es_nc, anulada, clientes(es_sucursal)').eq('anulada', false).order('id')
      if (desde) q = q.gte('fecha', desde)
      if (hasta) q = q.lte('fecha', hasta)
      const { data, error } = await q.range(desdeFila, desdeFila + 999)
      if (error) return filas
      filas.push(...(data ?? []).map(f => ({ total: Number(f.total), es_nc: !!f.es_nc, anulada: f.anulada, es_sucursal: !!(Array.isArray(f.clientes) ? f.clientes[0] : f.clientes)?.es_sucursal })))
      if ((data ?? []).length < 1000) return filas
    }
  }

  const [{ data: gastos, error: e1 }, { data: locales, error: e2 }, posberry, mayorista] = await Promise.all([
    gastosDelPeriodo(),
    supabase.from('locales_config').select('sucursal, tiene_fudo, orden').eq('activo', true).order('orden'),
    ventasPosberry(),
    facturasMayorista().then(sumarVentasMayorista),
  ])
  const porLocalPosberry: Record<string, Record<string, number>> = {}
  for (const f of posberry) {
    const m = (porLocalPosberry[f.local] ??= {})
    m[f.medio] = Math.round(((m[f.medio] ?? 0) + f.importe) * 100) / 100
  }

  if (e1) return NextResponse.json({ error: e1.message }, { status: 500 })
  if (e2) return NextResponse.json({ error: e2.message }, { status: 500 })

  // Gastos agrupados: { [local]: { [categoria]: total } }
  const gastosPorLocal: Record<string, Record<string, number>> = {}
  for (const g of gastos ?? []) {
    // Lo que no es gasto (retiros, bienes de uso, capital de préstamos) no va al Resumen.
    // Lo que no es gasto: retiros y bienes de uso, y los comprobantes solo para el crédito fiscal (20-12).
    if (g.uso_gastos === 'otro_pago' || g.uso_gastos === 'solo_iva' || !g.unidad) continue
    const local = g.unidad
    const cat = g.categoria || 'Sin clasificar'
    if (!gastosPorLocal[local]) gastosPorLocal[local] = {}
    gastosPorLocal[local][cat] = Math.round(((gastosPorLocal[local][cat] ?? 0) + Number(g.costo ?? 0)) * 100) / 100
  }

  // Todos los locales activos (en su orden) y los que tengan gastos aunque ya no estén.
  const conFudo = new Map((locales ?? []).map(l => [l.sucursal, l.tiene_fudo]))
  const nombres = [...(locales ?? []).map(l => l.sucursal), ...Object.keys(gastosPorLocal).filter(l => !conFudo.has(l)).sort()]

  const result = nombres.map(local => ({
    local,
    tieneFudo: conFudo.get(local) === true,
    gastos: Object.entries(gastosPorLocal[local] ?? {})
      .map(([categoria, total]) => ({ categoria, total }))
      .sort((a, b) => b.total - a.total),
    totalGastos: Object.values(gastosPorLocal[local] ?? {}).reduce((s, v) => s + v, 0),
    ventasPosberry: porLocalPosberry[local]
      ? { porMedio: porLocalPosberry[local], total: Math.round(Object.values(porLocalPosberry[local]).reduce((s, v) => s + v, 0) * 100) / 100 }
      : null,
    ventasMayorista: local === UNIDAD_MAYORISTA ? mayorista : null,
  }))

  return NextResponse.json(result)
}
