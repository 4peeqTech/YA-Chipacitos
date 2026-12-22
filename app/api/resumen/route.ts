import { NextRequest, NextResponse } from 'next/server'
import { createClient } from '@/lib/supabase/server'
import { UNIDAD_MAYORISTA } from '@/lib/gastos/cuentaCorriente'
import { sumarVentasMayorista, type FacturaVentaResumen } from '@/lib/ventasMayorista'
import { agruparGastos, tableroDeUnidad, type FilaCosto, type GastosUnidad } from '@/lib/gastos/estadoResultados'

// GET /api/resumen?desde=&hasta=
// Los gastos de cada local en el período como estado de resultados (T9, 22-12): por
// agrupación del Tablero, variables y fijos, y lo sin clasificar aparte. Las ventas
// (17-11) salen de Fudo: la pantalla las pide local por local a /api/fudo/ventas. Las
// de Goya e Ituzaingó, de Posberry; las del mayorista (21-12), de sus facturas, y van
// en YA! FABRICA con lo vendido a los locales aparte.
export async function GET(req: NextRequest) {
  const { searchParams } = new URL(req.url)
  const desde = searchParams.get('desde')
  const hasta = searchParams.get('hasta')

  const supabase = await createClient()

  // G3: el gasto de cada unidad es su costo (sin IVA si es RI, repartido entre
  // unidades, la NC resta). La vista ya deja afuera los anulados. De a 1000 filas:
  // un mes puede tener más.
  async function gastosDelPeriodo() {
    const filas: FilaCosto[] = []
    for (let desdeFila = 0; ; desdeFila += 1000) {
      let q = supabase.from('v_gastos_costo_unidad').select('unidad, cuenta, uso_gastos, costo').order('gasto_id')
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

  const [{ data: gastos, error: e1 }, { data: locales, error: e2 }, { data: cuentas, error: e3 }, { data: reglas, error: e4 }, posberry, mayorista, admin, veCobros, veFacturas] = await Promise.all([
    gastosDelPeriodo(),
    supabase.from('locales_config').select('sucursal, tiene_fudo, tipo, activo, orden').order('orden'),
    supabase.from('plan_cuentas').select('codigo, nombre, tablero_locales, tablero_fabrica'),
    supabase.from('tablero_comportamiento').select('tablero, agrupacion, comportamiento, orden'),
    ventasPosberry(),
    facturasMayorista().then(sumarVentasMayorista),
    // Sin estos permisos las ventas de Posberry no se ven: no son 0, son «sin permiso».
    supabase.rpc('es_admin').then(r => r.data === true),
    supabase.rpc('_tesoreria_ver').then(r => r.data === true),
    supabase.rpc('_clientes_cc_ver').then(r => r.data === true),
  ])
  const porLocalPosberry: Record<string, Record<string, number>> = {}
  for (const f of posberry) {
    const m = (porLocalPosberry[f.local] ??= {})
    m[f.medio] = Math.round(((m[f.medio] ?? 0) + f.importe) * 100) / 100
  }

  const fallo = e1 ?? e2 ?? e3 ?? e4
  if (fallo) return NextResponse.json({ error: fallo.message }, { status: 500 })

  const tipoPorUnidad = Object.fromEntries((locales ?? []).map(l => [l.sucursal, l.tipo]))
  const gastosPorLocal = agruparGastos(gastos ?? [], cuentas ?? [], reglas ?? [], tipoPorUnidad)
  const vacio: GastosUnidad = { variables: [], fijos: [], sinClasificar: [], fuera: 0 }

  // Todos los locales activos (en su orden) y los que tengan gastos aunque ya no estén.
  const activos = (locales ?? []).filter(l => l.activo)
  const conFudo = new Map(activos.map(l => [l.sucursal, l.tiene_fudo]))
  const nombres = [...activos.map(l => l.sucursal), ...Object.keys(gastosPorLocal).filter(l => !conFudo.has(l)).sort()]

  const result = nombres.map(local => ({
    local,
    tieneFudo: conFudo.get(local) === true,
    tablero: tableroDeUnidad(tipoPorUnidad[local]),
    gastos: gastosPorLocal[local] ?? vacio,
    ventasPosberry: porLocalPosberry[local]
      ? { porMedio: porLocalPosberry[local], total: Math.round(Object.values(porLocalPosberry[local]).reduce((s, v) => s + v, 0) * 100) / 100 }
      : null,
    ventasMayorista: local === UNIDAD_MAYORISTA ? mayorista : null,
    ventasSinPermiso: !admin && (local === UNIDAD_MAYORISTA ? !veFacturas
      : conFudo.get(local) === false && tipoPorUnidad[local] === 'local' && !veCobros),
  }))

  return NextResponse.json(result)
}
