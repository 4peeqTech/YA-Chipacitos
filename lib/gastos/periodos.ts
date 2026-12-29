// G9 · Mes cerrado. La regla vale en la base (triggers de 20261210200000):
// esto solo sirve para avisar en los formularios antes de guardar.

const MESES = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre']

/** '2026-10' → 'octubre 2026'. Lo que no es un período vuelve igual. */
export function nombrePeriodo(periodo: string): string {
  const m = /^(\d{4})-(\d{2})$/.exec(periodo)
  if (!m) return periodo
  const mes = MESES[Number(m[2]) - 1]
  return mes ? `${mes} ${m[1]}` : periodo
}

/** El período (AAAA-MM) de una fecha ISO; '' si no hay fecha. */
export function periodoDe(fecha: string | null | undefined): string {
  return fecha && /^\d{4}-\d{2}/.test(fecha) ? fecha.slice(0, 7) : ''
}

/**
 * El aviso de un formulario cuando la fecha (o el período de un gasto) cae en
 * un mes cerrado; null si está abierto.
 */
export function avisoMesCerrado(fechaOPeriodo: string | null | undefined, cerrados: readonly string[]): string | null {
  const periodo = periodoDe(fechaOPeriodo)
  if (!periodo || !cerrados.includes(periodo)) return null
  return `${capitalizar(nombrePeriodo(periodo))} está cerrado: no se va a poder guardar. Para cambiar algo de ese mes hay que reabrirlo (lo pide quien cierra los meses, en Gastos › Cerrar mes).`
}

/** «octubre 2026 está cerrado», con los meses que frenan un cambio de Fudo; null si no se sabe cuáles son. */
export function mesesEstanCerrados(meses: readonly string[] | null): string {
  if (!meses) return 'toca un mes que está cerrado'
  return `${new Intl.ListFormat('es').format(meses.map(nombrePeriodo))} ${meses.length === 1 ? 'está cerrado' : 'están cerrados'}`
}

/**
 * Los meses a los que puede ir un gasto de Fudo en espera: el suyo (aunque
 * esté cerrado, para mostrarlo) y los abiertos posteriores hasta el actual, del
 * más nuevo al más viejo. Uno anterior no: sus pagos de Fudo quedarían antes
 * del gasto (la base también lo rechaza).
 */
export function mesesParaElegir(hoy: string, mesFudo: string, cerrados: readonly string[]): { periodo: string; cerrado: boolean }[] {
  const actual = periodoDe(hoy)
  if (!actual) return []
  const [a, m] = actual.split('-').map(Number)
  const lista: string[] = []
  for (let i = 0; i < 12; i++) {
    const d = new Date(Date.UTC(a, m - 1 - i, 1))
    lista.push(`${d.getUTCFullYear()}-${String(d.getUTCMonth() + 1).padStart(2, '0')}`)
  }
  if (mesFudo && mesFudo <= actual && !lista.includes(mesFudo)) lista.push(mesFudo)
  return lista
    .filter(p => p === mesFudo || (p > mesFudo && !cerrados.includes(p)))
    .sort((x, y) => y.localeCompare(x))
    .map(p => ({ periodo: p, cerrado: cerrados.includes(p) }))
}

/** El mes que se propone para un gasto en espera: el suyo si se reabrió, si no el primero abierto después; '' si no hay ninguno. */
export function mesPropuesto(hoy: string, mesFudo: string, cerrados: readonly string[]): string {
  const opciones = mesesParaElegir(hoy, mesFudo, cerrados).filter(o => !o.cerrado).map(o => o.periodo).sort()
  return opciones[0] ?? ''
}

/**
 * El mes que toca cerrar, el único con el botón principal: uno reabierto (hay
 * que volver a cerrarlo, el más viejo); si no, el primero abierto después del
 * último cerrado; si no hay ninguno cerrado, el anterior al actual. Nunca el
 * actual (todavía no terminó), aunque se pueda cerrar desde su propio botón.
 */
export function mesQueSigue(meses: readonly { periodo: string; estado: string; reabierto_en?: string | null }[], actual: string): string | null {
  const orden = [...meses].sort((a, b) => a.periodo.localeCompare(b.periodo))
  const reabierto = orden.find(m => m.estado !== 'cerrado' && m.reabierto_en && m.periodo < actual)
  if (reabierto) return reabierto.periodo
  const ultimoCerrado = orden.filter(m => m.estado === 'cerrado').at(-1)?.periodo
  // El mes actual no: todavía no terminó.
  if (ultimoCerrado) return orden.find(m => m.estado !== 'cerrado' && m.periodo > ultimoCerrado && m.periodo < actual)?.periodo ?? null
  return orden.filter(m => m.estado !== 'cerrado' && m.periodo < actual).at(-1)?.periodo ?? null
}

function capitalizar(s: string): string {
  return s.charAt(0).toUpperCase() + s.slice(1)
}
