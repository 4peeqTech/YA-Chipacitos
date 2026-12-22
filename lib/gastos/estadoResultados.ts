// Resumen por local como estado de resultados (T9 del cierre de Gastos).
// Cada gasto cae en la agrupación del Tablero de su cuenta (plan_cuentas.tablero_locales
// o tablero_fabrica, según la unidad) y esa agrupación es variable, fija o queda fuera
// del resultado (tabla tablero_comportamiento, que corrige Nico).
//   ventas − variables = contribución marginal (y %), − fijos = resultado.
// Lo que no se puede ubicar (sin cuenta, cuenta sin agrupación, agrupación sin marcar)
// se muestra aparte como «sin clasificar» y no se resta.
// Autocontenido para que lo corra node --test sin compilar.

export type Tablero = 'locales' | 'fabrica'

export interface FilaCosto {
  unidad: string | null
  cuenta: string | null
  uso_gastos: string | null
  costo: number | string | null
}

export interface CuentaTablero {
  codigo: string
  nombre: string
  tablero_locales: string | null
  tablero_fabrica: string | null
}

export interface ReglaTablero {
  tablero: string
  agrupacion: string
  comportamiento: string
  orden: number
}

export interface Linea { nombre: string; total: number; orden: number }

export interface GastosUnidad {
  variables: Linea[]
  fijos: Linea[]
  sinClasificar: Linea[]
  /** Retiros, inversiones, capital de préstamos y demás que no van al resultado. */
  fuera: number
}

export interface EstadoResultados {
  ventas: number | null
  variables: number
  /** null si no se conocen las ventas. */
  contribucion: number | null
  /** Contribución sobre ventas, en %, con un decimal; null sin ventas. */
  margen: number | null
  fijos: number
  resultado: number | null
  sinClasificar: number
  fuera: number
}

const centavos = (n: number) => Math.round(n * 100) / 100

/** La fábrica, el depósito y la administración van con el tablero de fábrica; los locales y la churrería, con el de locales. */
export function tableroDeUnidad(tipo: string | null | undefined): Tablero {
  return tipo === 'fabrica' || tipo === 'deposito' || tipo === 'administracion' ? 'fabrica' : 'locales'
}

/** «Personal (unidad Adm. central → …)» se muestra como «Personal». */
const etiqueta = (agrupacion: string) => agrupacion.replace(/\s*\(.*\)\s*$/, '')

const porOrden = (a: Linea, b: Linea) => a.orden - b.orden || b.total - a.total || a.nombre.localeCompare(b.nombre, 'es')
const porTotal = (a: Linea, b: Linea) => b.total - a.total || a.nombre.localeCompare(b.nombre, 'es')

function sumar(lineas: Map<string, Linea>, nombre: string, orden: number, importe: number) {
  const l = lineas.get(nombre)
  if (l) { l.total = centavos(l.total + importe); l.orden = Math.min(l.orden, orden) }
  else lineas.set(nombre, { nombre, total: centavos(importe), orden })
}

interface Acumulado { variables: Map<string, Linea>; fijos: Map<string, Linea>; sinClasificar: Map<string, Linea>; fuera: number }
const nuevo = (): Acumulado => ({ variables: new Map(), fijos: new Map(), sinClasificar: new Map(), fuera: 0 })
const cerrar = (a: Acumulado): GastosUnidad => ({
  variables: [...a.variables.values()].sort(porOrden),
  fijos: [...a.fijos.values()].sort(porOrden),
  sinClasificar: [...a.sinClasificar.values()].sort(porTotal),
  fuera: centavos(a.fuera),
})

/** Los gastos del período de cada unidad, por agrupación del Tablero. */
export function agruparGastos(
  filas: FilaCosto[],
  cuentas: CuentaTablero[],
  reglas: ReglaTablero[],
  tipoPorUnidad: Record<string, string | null | undefined>,
): Record<string, GastosUnidad> {
  const plan = new Map(cuentas.map(c => [c.codigo, c]))
  const regla = new Map(reglas.map(r => [`${r.tablero}|${r.agrupacion}`, r]))
  const acc: Record<string, Acumulado> = {}

  for (const f of filas) {
    // Los comprobantes solo para el crédito fiscal no son gasto.
    if (!f.unidad || f.uso_gastos === 'solo_iva') continue
    const importe = Number(f.costo ?? 0)
    if (!importe) continue
    const a = (acc[f.unidad] ??= nuevo())
    // Retiros, bienes de uso y capital de préstamos: fuera del resultado.
    if (f.uso_gastos === 'otro_pago') { a.fuera += importe; continue }
    if (!f.cuenta) { sumar(a.sinClasificar, 'Sin cuenta', 0, importe); continue }
    const c = plan.get(f.cuenta)
    if (!c) { sumar(a.sinClasificar, f.cuenta, 0, importe); continue }
    const tablero = tableroDeUnidad(tipoPorUnidad[f.unidad])
    const agrupacion = tablero === 'fabrica' ? c.tablero_fabrica : c.tablero_locales
    if (!agrupacion) { sumar(a.sinClasificar, `${c.codigo} ${c.nombre}`, 0, importe); continue }
    const r = regla.get(`${tablero}|${agrupacion}`)
    if (!r) { sumar(a.sinClasificar, `«${agrupacion}» sin marcar en el tablero`, 0, importe); continue }
    if (r.comportamiento === 'variable') sumar(a.variables, etiqueta(agrupacion), r.orden, importe)
    else if (r.comportamiento === 'fijo') sumar(a.fijos, etiqueta(agrupacion), r.orden, importe)
    else a.fuera += importe
  }

  return Object.fromEntries(Object.entries(acc).map(([u, a]) => [u, cerrar(a)]))
}

/** Junta los gastos de varias unidades (el total del grupo): suma las agrupaciones de igual nombre. */
export function sumarGastos(lista: GastosUnidad[]): GastosUnidad {
  const a = nuevo()
  for (const g of lista) {
    for (const l of g.variables) sumar(a.variables, l.nombre, l.orden, l.total)
    for (const l of g.fijos) sumar(a.fijos, l.nombre, l.orden, l.total)
    for (const l of g.sinClasificar) sumar(a.sinClasificar, l.nombre, l.orden, l.total)
    a.fuera += g.fuera
  }
  return cerrar(a)
}

const total = (ls: Linea[]) => centavos(ls.reduce((s, l) => s + l.total, 0))

export function estadoResultados(ventas: number | null, g: GastosUnidad): EstadoResultados {
  const variables = total(g.variables)
  const fijos = total(g.fijos)
  const v = ventas === null ? null : centavos(ventas)
  const contribucion = v === null ? null : centavos(v - variables)
  return {
    ventas: v,
    variables,
    contribucion,
    margen: contribucion !== null && v !== null && v > 0 ? Math.round((contribucion / v) * 1000) / 10 : null,
    fijos,
    resultado: contribucion === null ? null : centavos(contribucion - fijos),
    sinClasificar: total(g.sinClasificar),
    fuera: centavos(g.fuera),
  }
}
