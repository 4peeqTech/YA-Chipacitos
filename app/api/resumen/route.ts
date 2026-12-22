import { NextRequest, NextResponse } from 'next/server'
import { createClient, type PostgrestError } from '@supabase/supabase-js'
import type { Database } from '@/lib/database.types'
import { cargarAcceso } from '@/lib/permisos/servidor'
import { puedePantalla } from '@/lib/permisos/acceso'
import { recibeTotalesDelResumen } from '@/lib/gastos/resumenAcceso'
import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import { UNIDAD_MAYORISTA } from '@/lib/gastos/cuentaCorriente'
import { traerTodo } from '@/lib/traerTodo'
import { comprasALaFabrica, sumarVentasMayorista } from '@/lib/ventasMayorista'
import { agruparGastos, tableroDeUnidad, type GastosUnidad } from '@/lib/gastos/estadoResultados'
import { conComprasDePosberry, rangoDelMes, sumarIvaVentas, type FilaCostoGasto } from '@/lib/gastos/resumenMes'
import { origenDeCompras } from '@/lib/tesoreria/comprasInternas'
import { comparableConPosberry, controlCruzado } from '@/lib/tesoreria/liquidacion'

// GET /api/resumen?mes=AAAA-MM
// Un mes de cada local como estado de resultados (T9, 22-12), sin IVA (T12). Las ventas de
// los locales con Fudo las pide la pantalla a /api/fudo/ventas, local por local; acá va el
// IVA de sus comprobantes para descontárselo. Goya e Ituzaingó cobran por Posberry y las del
// mayorista salen de sus facturas. Las compras de cada local a la fábrica son esas mismas
// facturas: reemplazan a las que el local cargó en Fudo, que quedan para el control cruzado.
// La respuesta lleva solo totales por local: ni facturas ni clientes.

/** Lee con la llave del servidor, sin los permisos de la base: solo después de recibeTotalesDelResumen. */
const clienteServidor = () => createClient<Database>(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.SUPABASE_SERVICE_ROLE_KEY!, {
  auth: { persistSession: false, autoRefreshToken: false },
})

export async function GET(req: NextRequest) {
  const { acceso } = await cargarAcceso()
  if (!acceso) return NextResponse.json({ error: 'No autorizado' }, { status: 401 })
  if (!acceso.esAdmin && !puedePantalla(acceso, 'resumen')) return NextResponse.json({ error: 'No autorizado' }, { status: 403 })

  const mes = new URL(req.url).searchParams.get('mes') ?? ''
  const rango = rangoDelMes(mes, hoyISOArgentina())
  if (!rango) return NextResponse.json({ error: 'Elegí un mes que ya haya empezado.' }, { status: 400 })
  const { desde, hasta } = rango

  const supabase = await createClientTipado()
  const recibeTotales = recibeTotalesDelResumen(acceso)
  // Las cuatro tablas que piden Tesorería o la cuenta corriente de clientes.
  const plata = recibeTotales ? clienteServidor() : supabase

  // De a 1000 filas: un mes puede tener más. Un gasto repartido son varias filas con el mismo
  // gasto_id: sin ordenar también por unidad, al cambiar de página se podía repetir o saltear una.
  const gastosDelMes = () => traerTodo<FilaCostoGasto, PostgrestError>((a, b) =>
    supabase.from('v_gastos_costo_unidad').select('gasto_id, unidad, cuenta, uso_gastos, costo')
      // Por período (16-12): el mes al que se imputa cada gasto, no la fecha de la factura.
      .eq('periodo', mes).order('gasto_id').order('unidad').range(a, b))

  // Las compras internas que cargó cada local, para saber de quién es cada una.
  const comprasCargadas = () => traerTodo((a, b) =>
    supabase.from('v_gastos_todos').select('id, local, fecha, monto, signo, fudo_proveedor, proveedor_nombre')
      .eq('uso_gastos', 'compra_interna').neq('estado', 'Anulado').eq('en_espera', false)
      .or(`periodo.eq.${mes},and(periodo.is.null,fecha.gte.${desde},fecha.lte.${hasta})`)
      .order('id').range(a, b))

  const ventasPosberry = () => traerTodo((a, b) =>
    plata.from('fudo_cobros_dia').select('local, medio, importe').eq('caja_fudo', 'Posberry')
      .gte('fecha', desde).lte('fecha', hasta).order('id').range(a, b))

  const facturasMayorista = () => traerTodo((a, b) =>
    plata.from('facturas_venta').select('fecha, tipo, neto, total, es_nc, anulada, clientes(local)').eq('anulada', false)
      .gte('fecha', desde).lte('fecha', hasta).order('id').range(a, b))

  const [rGastos, rCompras, rLocales, rCuentas, rReglas, rPosberry, rFacturas, rClientes, admin, leeCobros, leeFacturas] = await Promise.all([
    gastosDelMes(),
    comprasCargadas(),
    supabase.from('locales_config').select('sucursal, tiene_fudo, tipo, activo, orden').order('orden'),
    supabase.from('plan_cuentas').select('codigo, nombre, tablero_locales, tablero_fabrica'),
    supabase.from('tablero_comportamiento').select('tablero, agrupacion, comportamiento, orden'),
    ventasPosberry(),
    facturasMayorista(),
    plata.from('clientes').select('local').not('local', 'is', null),
    // Sin estos permisos la base no devuelve filas ni error: no es 0, es «sin permiso».
    supabase.rpc('es_admin').then(r => r.data === true),
    supabase.rpc('_tesoreria_ver').then(r => r.data === true),
    supabase.rpc('_clientes_cc_ver').then(r => r.data === true),
  ])
  const veCobros = leeCobros || recibeTotales
  const veFacturas = leeFacturas || recibeTotales
  const locales = rLocales.data ?? []
  // El IVA de cada local con Fudo, en paralelo: son miles de comprobantes por mes.
  const conIva = locales.filter(l => l.tiene_fudo)
  const rIva = await Promise.all(conIva.map(l => traerTodo((a, b) =>
    plata.from('fudo_comprobantes').select('tipo, iva').eq('local', l.sucursal)
      .gte('fecha', desde).lte('fecha', hasta).order('id').range(a, b))))

  // Si falla cualquiera, el error: con datos a medias el resultado daría mal sin avisar.
  const fallo = [rGastos, rCompras, rLocales, rCuentas, rReglas, rPosberry, rFacturas, rClientes, ...rIva].find(r => r.error)?.error
  if (fallo) {
    console.error('[resumen] no se pudo armar el resumen por local', { mes, error: fallo })
    return NextResponse.json({ error: fallo.message }, { status: 500 })
  }

  const ivaPorLocal = Object.fromEntries(conIva.map((l, i) => [l.sucursal, sumarIvaVentas(rIva[i].data ?? [])]))
  const facturas = (rFacturas.data ?? []).map(f => ({
    fecha: f.fecha, tipo: f.tipo, neto: Number(f.neto), total: Number(f.total), es_nc: !!f.es_nc, anulada: f.anulada, local: f.clientes?.local ?? null,
  }))
  const mayorista = sumarVentasMayorista(facturas, UNIDAD_MAYORISTA)
  const compras = comprasALaFabrica(facturas, UNIDAD_MAYORISTA)
  const vinculados = [...new Set((rClientes.data ?? []).flatMap(c => c.local && c.local !== UNIDAD_MAYORISTA ? [c.local] : []))]

  const cargadas = (rCompras.data ?? []).map(g => ({
    id: g.id ?? '', local: g.local, fecha: g.fecha ?? '', monto: Number(g.signo ?? 1) * Number(g.monto), proveedor: g.proveedor_nombre ?? g.fudo_proveedor,
  }))
  const origenes = origenDeCompras(cargadas, facturas)

  const porLocalPosberry: Record<string, Record<string, number>> = {}
  for (const f of rPosberry.data ?? []) {
    const m = (porLocalPosberry[f.local] ??= {})
    m[f.medio] = Math.round(((m[f.medio] ?? 0) + Number(f.importe)) * 100) / 100
  }

  const tipoPorUnidad = Object.fromEntries(locales.map(l => [l.sucursal, l.tipo]))
  const veTodo = admin || (veCobros && veFacturas)
  // Sin permiso para las facturas quedan las compras de Fudo: tampoco ve las ventas, así que no hay resultado que inflar.
  const filas = admin || veFacturas ? conComprasDePosberry(rGastos.data ?? [], origenes, compras, vinculados) : rGastos.data ?? []
  const gastosPorLocal = agruparGastos(filas, rCuentas.data ?? [], rReglas.data ?? [], tipoPorUnidad)
  const vacio: GastosUnidad = { variables: [], fijos: [], sinClasificar: [], fuera: 0 }

  // Todos los locales activos (en su orden) y los que tengan gastos aunque ya no estén.
  const activos = locales.filter(l => l.activo)
  const conFudo = new Map(activos.map(l => [l.sucursal, l.tiene_fudo]))
  const nombres = [...activos.map(l => l.sucursal), ...Object.keys(gastosPorLocal).filter(l => !conFudo.has(l)).sort()]

  const resultado = nombres.map(local => {
    const esLocal = tipoPorUnidad[local] === 'local'
    return {
      local,
      tieneFudo: conFudo.get(local) === true,
      tablero: tableroDeUnidad(tipoPorUnidad[local]),
      gastos: gastosPorLocal[local] ?? vacio,
      ventasPosberry: porLocalPosberry[local]
        ? { porMedio: recibeTotales ? {} : porLocalPosberry[local], total: Math.round(Object.values(porLocalPosberry[local]).reduce((s, v) => s + v, 0) * 100) / 100 }
        : null,
      ventasMayorista: local === UNIDAD_MAYORISTA ? mayorista : null,
      /** El IVA de sus ventas; null si no hay comprobantes importados (van con lo cobrado y un aviso). */
      iva: ivaPorLocal[local] ?? null,
      ventasSinPermiso: !admin && (local === UNIDAD_MAYORISTA ? !veFacturas : esLocal && !veCobros),
      /** De dónde salen sus compras a la fábrica: Posberry (con cuántas facturas) o, sin cliente vinculado, Fudo. */
      compras: esLocal ? { vinculado: vinculados.includes(local), facturas: compras[local]?.facturas ?? 0 } : null,
    }
  })

  // Control cruzado (Nico): lo que vendió el mayorista contra lo que cargó cada local, por el total del comprobante.
  let control = null
  if (veTodo) {
    const locales = activos.filter(l => l.tipo === 'local').map(l => l.sucursal)
    const fudo: Record<string, number> = {}
    const posberry: Record<string, { total: number; es_nc: boolean }[]> = {}
    for (const l of locales) {
      fudo[l] = comparableConPosberry(cargadas.filter(c => c.local === l).map(c => ({ monto: c.monto, origen: origenes[c.id] })))
      posberry[l] = facturas.filter(f => f.local === l)
    }
    control = controlCruzado(locales, fudo, posberry)
  }

  return NextResponse.json({ mes, ...rango, locales: resultado, control })
}
