// Editar el plan de cuentas: lo que la pantalla necesita saber antes de llamar a las funciones de la base
// (20261231150000_plan_cuentas_editar.sql). Las reglas que valen son las de allá.
// Autocontenido para que lo corra node --test sin compilar.

export type TableroPlan = 'locales' | 'fabrica'
export type Comportamiento = 'variable' | 'fijo' | 'fuera'

export interface LineaResumen { tablero: string; agrupacion: string; comportamiento: string; orden: number }

export const ETIQUETA_COMPORTAMIENTO: Record<Comportamiento, string> = { variable: 'Variable', fijo: 'Fijo', fuera: 'Queda afuera' }

export const NOMBRE_TABLERO: Record<TableroPlan, string> = { locales: 'los locales', fabrica: 'la fábrica' }

/** «Personal (unidad Adm. central → …)» se muestra «Personal»; «—» es una línea que no suma. */
export function nombreLinea(agrupacion: string): string {
  if (agrupacion === '—') return 'No suma'
  return agrupacion.replace(/\s*\(.*\)\s*$/, '')
}

/** Las de ventas y las que nunca van al resultado quedan siempre afuera (tablero_comportamiento_guardar). */
export function lineaCambiable(agrupacion: string): boolean {
  return agrupacion !== '—' && !agrupacion.startsWith('Ventas') && !agrupacion.startsWith('No va ')
}

const COMO_SUMA: Record<string, string> = { variable: 'gasto variable', fijo: 'gasto fijo', fuera: 'queda afuera' }

/** Las líneas de un tablero para elegir, en su orden, cada una con cómo suma. */
export function opcionesLinea(lineas: LineaResumen[], tablero: TableroPlan): { value: string; label: string; detalle: string }[] {
  return lineas.filter(l => l.tablero === tablero).sort((a, b) => a.orden - b.orden)
    .map(l => ({ value: l.agrupacion, label: nombreLinea(l.agrupacion), detalle: COMO_SUMA[l.comportamiento] ?? l.comportamiento }))
}

interface CuentaMinima { padre: string | null; imputable: boolean; tableroLocales: string | null; tableroFabrica: string | null }

/** La línea que más usan las otras cuentas de la categoría: así cae una cuenta nueva si no se elige otra. */
export function lineaSugerida(plan: CuentaMinima[], padre: string, tablero: TableroPlan): string {
  const veces = new Map<string, number>()
  for (const c of plan) {
    const l = tablero === 'locales' ? c.tableroLocales : c.tableroFabrica
    if (c.padre === padre && c.imputable && l) veces.set(l, (veces.get(l) ?? 0) + 1)
  }
  return [...veces].sort((a, b) => b[1] - a[1])[0]?.[0] ?? ''
}

/** Cómo estaba la cuenta al abrirla. La base rechaza el cambio si otra persona la cambió mientras tanto. */
export interface VistoCuenta { nombre: string; incluye: string | null; tablero_locales: string | null; tablero_fabrica: string | null; activa: boolean }

export function vistoDe(c: { nombre: string; incluye: string | null; tableroLocales: string | null; tableroFabrica: string | null; activa: boolean }): VistoCuenta {
  return { nombre: c.nombre, incluye: c.incluye, tablero_locales: c.tableroLocales, tablero_fabrica: c.tableroFabrica, activa: c.activa }
}

/** Qué usa una cuenta (plan_cuenta_uso). */
export interface UsoCuenta { gastos: number; movimientos: number; reglas: number; repite: number; proveedores: number; fija: boolean }

export function leerUso(json: unknown): UsoCuenta {
  const u = (json ?? {}) as Record<string, unknown>
  const n = (k: string) => Number(u[k] ?? 0)
  return { gastos: n('gastos'), movimientos: n('movimientos'), reglas: n('reglas'), repite: n('repite'), proveedores: n('proveedores'), fija: u.fija === true }
}

const cuantos = (n: number, uno: string, varios: string) => (n === 0 ? null : `${n} ${n === 1 ? uno : varios}`)

/** «2 reglas de Fudo, 1 gasto que se repite y 3 proveedores». */
export function enumerar(partes: (string | null)[]): string {
  const p = partes.filter((x): x is string => !!x)
  return p.length < 2 ? p.join('') : `${p.slice(0, -1).join(', ')} y ${p[p.length - 1]}`
}

/** Lo ya cargado: queda igual aunque la cuenta se apague. */
export const textoCargado = (u: UsoCuenta) => enumerar([cuantos(u.gastos, 'gasto', 'gastos'), cuantos(u.movimientos, 'movimiento de plata', 'movimientos de plata')])

/** Lo que la va a seguir usando: al apagarla tiene que pasar a otra. */
export const textoSigue = (u: Pick<UsoCuenta, 'reglas' | 'repite' | 'proveedores'>) => enumerar([
  cuantos(u.reglas, 'regla de Fudo', 'reglas de Fudo'),
  cuantos(u.repite, 'gasto que se repite', 'gastos que se repiten'),
  cuantos(u.proveedores, 'proveedor', 'proveedores'),
])

export interface CambioPlan {
  id: number
  tabla: string
  registro: string
  accion: string
  antes: Record<string, unknown> | null
  despues: Record<string, unknown> | null
  en: string
  persona: string | null
  nombre: string | null
  se_deshace: boolean
}

const CAMPOS: [string, string][] = [['nombre', 'Nombre'], ['incluye', 'Qué entra'], ['tablero_locales', 'Resumen de los locales'], ['tablero_fabrica', 'Resumen de la fábrica']]

function valor(campo: string, v: unknown): string {
  if (v == null || v === '') return 'vacío'
  return campo.startsWith('tablero_') ? nombreLinea(String(v)) : String(v)
}

/** Un cambio del historial en palabras: qué se hizo y, debajo, el antes y el después. */
export function describirCambio(c: CambioPlan, nombreDe: (codigo: string) => string): { titulo: string; detalle: string[] } {
  const antes = c.antes ?? {}
  const despues = c.despues ?? {}
  if (c.tabla === 'tablero_comportamiento') {
    const tablero = c.registro.startsWith('fabrica') ? NOMBRE_TABLERO.fabrica : NOMBRE_TABLERO.locales
    const como = (v: unknown) => ETIQUETA_COMPORTAMIENTO[v as Comportamiento] ?? String(v ?? '')
    return { titulo: `Cambió la línea «${nombreLinea(c.nombre ?? '')}» de ${tablero}`, detalle: [`${como(antes.comportamiento)} → ${como(despues.comportamiento)}`] }
  }
  const n = `«${c.nombre ?? c.registro}»`
  if (c.accion === 'alta') return { titulo: `Agregó ${n}`, detalle: [`Número ${c.registro}`] }
  if (c.accion === 'baja') return { titulo: `Borró ${n}`, detalle: [`Número ${c.registro}`] }
  if ('codigo' in antes) return { titulo: `Movió ${n}`, detalle: [`Número ${antes.codigo} → ${despues.codigo}`] }
  if ('activa' in antes) {
    if (despues.activa === true) return { titulo: `Encendió ${n}`, detalle: [] }
    const p = despues.pasa_a as { cuenta: string; reglas?: unknown[]; repite?: unknown[]; proveedores?: unknown[] } | undefined
    const que = p && textoSigue({ reglas: p.reglas?.length ?? 0, repite: p.repite?.length ?? 0, proveedores: p.proveedores?.length ?? 0 })
    return { titulo: `Apagó ${n}`, detalle: p && que ? [`A «${nombreDe(p.cuenta)}»: ${que}`] : [] }
  }
  return {
    titulo: `Cambió ${n}`,
    detalle: CAMPOS.filter(([k]) => k in despues).map(([k, etiqueta]) => `${etiqueta}: ${valor(k, antes[k])} → ${valor(k, despues[k])}`),
  }
}
