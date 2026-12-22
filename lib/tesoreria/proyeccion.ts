// Tesorería › Proyección (reunión del 09-12): «¿me alcanza la plata las próximas
// semanas?». La base devuelve, sin agrupar, lo que entra y sale
// (tesoreria_proyeccion_fuentes); acá se arma la tabla por semana.
// Funciones puras: proyeccion.test.mjs (npm test).

export type TipoFuente =
  | 'saldo' | 'vencimiento' | 'cheque_propio' | 'cheque_terceros' | 'tarjeta' | 'recurrente' | 'fudo' | 'cliente'

export interface FuenteProyeccion {
  tipo: TipoFuente
  /** AAAA-MM-DD. En 'tarjeta' es el primer día del mes del resumen (null = deuda anterior). */
  fecha: string | null
  importe: number
  descripcion: string
  /** En 'tarjeta', el día de cierre; en 'cliente', cuántos comprobantes debe. */
  detalle: string | null
  unidad: string | null
  refId: string | null
}

export interface LineaProyeccion {
  fecha: string | null
  descripcion: string
  detalle: string | null
  importe: number
  unidad: string | null
  /** Ya tenía que pasar (vence o se cobraba antes de hoy) y cae en la primera semana. */
  atrasado: boolean
}

export type ClaveGrupo =
  | 'cheques_terceros' | 'fudo'
  | 'vencido' | 'vencimientos' | 'cheques_propios' | 'tarjetas' | 'recurrentes'

export interface GrupoProyeccion {
  clave: ClaveGrupo
  etiqueta: string
  total: number
  lineas: LineaProyeccion[]
}

export interface SemanaProyeccion {
  desde: string
  hasta: string
  inicio: number
  entra: number
  sale: number
  fin: number
  entradas: GrupoProyeccion[]
  salidas: GrupoProyeccion[]
}

export interface FudoMedio {
  medio: string
  /** T8: días que tarda en acreditarse (Parámetros › Medios de pago). */
  acreditacion: number
  semanal: number
}

export interface FudoLocal {
  local: string
  /** Lo que entró en la ventana que se usó para promediar. */
  total: number
  dias: number
  /** Promedio semanal entero (todos los medios, sin descontar la acreditación). */
  semanal: number
  medios: FudoMedio[]
}

export interface Proyeccion {
  hoy: string
  saldoInicial: number
  cuentas: { nombre: string; tipo: string; unidad: string | null; saldo: number }[]
  semanas: SemanaProyeccion[]
  /** Vencimientos de gastos anteriores a hoy (cuentan o no en la semana 1 según la opción). */
  vencido: { total: number; cantidad: number; contado: boolean }
  fudo: { semanal: number; locales: FudoLocal[] }
  /** Lo que deben los clientes: sin plazo por cliente, no se pone en ninguna semana. */
  clientes: { total: number; lineas: LineaProyeccion[] }
  /** La primera semana que termina en negativo (null si alcanza). */
  primeraEnRojo: number | null
}

export const SEMANAS_PROYECCION = 6
/** Días que se promedian de Fudo (hasta ayer). */
export const DIAS_FUDO = 28
/** Un resumen de tarjeta vence unos días después del cierre: se estima. */
export const DIAS_CIERRE_A_VENCIMIENTO = 10

const ETIQUETAS: Record<ClaveGrupo, string> = {
  cheques_terceros: 'Cheques de terceros que se cobran',
  fudo: 'Ventas en los locales (promedio)',
  vencido: 'Vencido sin pagar',
  vencimientos: 'Vencimientos de la agenda',
  cheques_propios: 'Cheques propios que se debitan',
  tarjetas: 'Resúmenes de tarjeta',
  recurrentes: 'Gastos que se repiten (todavía no generados)',
}
const ORDEN_ENTRADAS: ClaveGrupo[] = ['cheques_terceros', 'fudo']
const ORDEN_SALIDAS: ClaveGrupo[] = ['vencido', 'vencimientos', 'cheques_propios', 'tarjetas', 'recurrentes']

const centavos = (n: number) => Math.round(n * 100) / 100

/** AAAA-MM-DD más n días (UTC, sin horas). */
export function sumarDias(fecha: string, dias: number): string {
  const [a, m, d] = fecha.split('-').map(Number)
  return new Date(Date.UTC(a, m - 1, d + dias)).toISOString().slice(0, 10)
}

function diasEntre(desde: string, hasta: string): number {
  const t = (f: string) => { const [a, m, d] = f.split('-').map(Number); return Date.UTC(a, m - 1, d) }
  return Math.round((t(hasta) - t(desde)) / 86400000)
}

/**
 * Cuándo vence el resumen de un mes: el día de cierre de ese mes (o el último
 * día, si no hay o el mes es más corto) más DIAS_CIERRE_A_VENCIMIENTO.
 */
export function venceResumen(mes: string, diaCierre: number | null): string {
  const [a, m] = mes.split('-').map(Number)
  const ultimo = new Date(Date.UTC(a, m, 0)).getUTCDate()
  const dia = diaCierre != null && diaCierre >= 1 ? Math.min(diaCierre, ultimo) : ultimo
  return sumarDias(`${mes.slice(0, 7)}-${String(dia).padStart(2, '0')}`, DIAS_CIERRE_A_VENCIMIENTO)
}

/**
 * Promedio semanal de Fudo por local y medio: lo que entró dividido los días de
 * la ventana del local (desde su primer día con datos, como mucho DIAS_FUDO
 * atrás, hasta ayer) por 7. Un día sin ventas dentro de la ventana cuenta como
 * cero. Cada fila trae el medio en `descripcion` y sus días de acreditación en
 * `detalle` (T8); sin eso, cuenta como un solo medio que entra el mismo día.
 */
export function promedioFudo(filas: FuenteProyeccion[], hoy: string): FudoLocal[] {
  const ayer = sumarDias(hoy, -1)
  const inicio = sumarDias(hoy, -DIAS_FUDO)
  const porLocal = new Map<string, { total: number; primero: string; medios: Map<string, { total: number; acreditacion: number }> }>()
  for (const f of filas) {
    if (f.tipo !== 'fudo' || !f.fecha || f.fecha < inicio || f.fecha > ayer) continue
    const local = f.unidad ?? f.descripcion
    const p = porLocal.get(local) ?? { total: 0, primero: f.fecha, medios: new Map() }
    p.total += f.importe
    if (f.fecha < p.primero) p.primero = f.fecha
    const medio = f.unidad ? f.descripcion : 'Ventas'
    const acreditacion = Math.max(0, Math.trunc(Number(f.detalle ?? 0)) || 0)
    const m = p.medios.get(medio) ?? { total: 0, acreditacion }
    m.total += f.importe
    p.medios.set(medio, m)
    porLocal.set(local, p)
  }
  return [...porLocal.entries()]
    .map(([local, p]) => {
      const dias = diasEntre(p.primero, ayer) + 1
      const medios = [...p.medios.entries()]
        .map(([medio, m]) => ({ medio, acreditacion: m.acreditacion, semanal: centavos((m.total / dias) * 7) }))
        .sort((a, b) => b.semanal - a.semanal || a.medio.localeCompare(b.medio))
      return { local, total: centavos(p.total), dias, semanal: centavos((p.total / dias) * 7), medios }
    })
    .sort((a, b) => b.semanal - a.semanal || a.local.localeCompare(b.local))
}

/**
 * T8: de los 7 días de la semana `semana` (0 = la que empieza hoy), cuántos traen
 * plata de un medio que tarda `acreditacion` días: lo vendido desde hoy entra
 * `acreditacion` días después (lo vendido antes ya está en el saldo de la cuenta).
 */
export function diasQueSeCobran(semana: number, acreditacion: number): number {
  const desde = semana * 7
  return Math.max(0, Math.min(7, desde + 7 - Math.max(desde, acreditacion)))
}

function linea(f: FuenteProyeccion, fecha: string | null, hoy: string, detalle = f.detalle): LineaProyeccion {
  return {
    fecha, descripcion: f.descripcion, detalle, importe: centavos(f.importe), unidad: f.unidad,
    atrasado: fecha != null && fecha < hoy,
  }
}

export function armarProyeccion(
  fuentes: FuenteProyeccion[],
  hoy: string,
  opciones: { semanas?: number; contarVencido?: boolean } = {},
): Proyeccion {
  const n = opciones.semanas ?? SEMANAS_PROYECCION
  const contarVencido = opciones.contarVencido ?? true
  const fin = sumarDias(hoy, n * 7 - 1)

  // Semana de una fecha (lo atrasado va a la primera); null = fuera del horizonte.
  const semanaDe = (fecha: string | null): number | null => {
    if (fecha == null || fecha < hoy) return 0
    if (fecha > fin) return null
    return Math.floor(diasEntre(hoy, fecha) / 7)
  }

  const grupos: Map<ClaveGrupo, LineaProyeccion[]>[] = Array.from({ length: n }, () => new Map())
  const agregar = (semana: number | null, clave: ClaveGrupo, l: LineaProyeccion) => {
    if (semana == null) return
    const g = grupos[semana]
    g.set(clave, [...(g.get(clave) ?? []), l])
  }

  const cuentas: Proyeccion['cuentas'] = []
  const clientes: LineaProyeccion[] = []
  let vencidoTotal = 0
  let vencidoCant = 0

  for (const f of fuentes) {
    switch (f.tipo) {
      case 'saldo':
        cuentas.push({ nombre: f.descripcion, tipo: f.detalle ?? '', unidad: f.unidad, saldo: centavos(f.importe) })
        break
      case 'vencimiento': {
        if (f.fecha != null && f.fecha < hoy) {
          vencidoTotal += f.importe
          vencidoCant++
          if (contarVencido) agregar(0, 'vencido', linea(f, f.fecha, hoy))
        } else {
          agregar(semanaDe(f.fecha), 'vencimientos', linea(f, f.fecha, hoy))
        }
        break
      }
      case 'cheque_propio':
        agregar(semanaDe(f.fecha), 'cheques_propios', linea(f, f.fecha, hoy))
        break
      case 'cheque_terceros':
        agregar(semanaDe(f.fecha), 'cheques_terceros', linea(f, f.fecha, hoy))
        break
      case 'tarjeta': {
        const diaCierre = f.detalle != null && f.detalle !== '' ? Number(f.detalle) : null
        const vence = f.fecha ? venceResumen(f.fecha, diaCierre) : null
        const detalle = f.fecha ? 'vencimiento aproximado' : 'deuda anterior a la carga'
        agregar(semanaDe(vence), 'tarjetas', linea(f, vence, hoy, detalle))
        break
      }
      case 'recurrente':
        agregar(semanaDe(f.fecha), 'recurrentes', linea(f, f.fecha, hoy))
        break
      case 'cliente':
        clientes.push(linea(f, f.fecha, hoy))
        break
      case 'fudo':
        break
    }
  }

  const locales = promedioFudo(fuentes, hoy)
  const fudoSemanal = centavos(locales.reduce((s, l) => s + l.semanal, 0))
  if (locales.length > 0) {
    for (let i = 0; i < n; i++) {
      for (const l of locales) {
        const importe = centavos(l.medios.reduce((s, m) => s + (m.semanal / 7) * diasQueSeCobran(i, m.acreditacion), 0))
        if (importe <= 0) continue
        const promedio = `promedio de ${l.dias} ${l.dias === 1 ? 'día' : 'días'}`
        grupos[i].set('fudo', [...(grupos[i].get('fudo') ?? []), {
          fecha: null, descripcion: l.local,
          detalle: l.medios.some(m => m.semanal > 0 && diasQueSeCobran(i, m.acreditacion) < 7)
            ? `${promedio} · sin lo que se acredita después` : promedio,
          importe, unidad: l.local, atrasado: false,
        }])
      }
    }
  }

  const armarGrupos = (g: Map<ClaveGrupo, LineaProyeccion[]>, orden: ClaveGrupo[]): GrupoProyeccion[] =>
    orden.filter(c => g.has(c)).map(c => {
      const lineas = [...g.get(c)!].sort((a, b) => (a.fecha ?? '').localeCompare(b.fecha ?? '') || b.importe - a.importe)
      return { clave: c, etiqueta: ETIQUETAS[c], total: centavos(lineas.reduce((s, l) => s + l.importe, 0)), lineas }
    })

  const saldoInicial = centavos(cuentas.reduce((s, c) => s + c.saldo, 0))
  const semanas: SemanaProyeccion[] = []
  let arrastre = saldoInicial
  let primeraEnRojo: number | null = null
  for (let i = 0; i < n; i++) {
    const entradas = armarGrupos(grupos[i], ORDEN_ENTRADAS)
    const salidas = armarGrupos(grupos[i], ORDEN_SALIDAS)
    const entra = centavos(entradas.reduce((s, g) => s + g.total, 0))
    const sale = centavos(salidas.reduce((s, g) => s + g.total, 0))
    const finSemana = centavos(arrastre + entra - sale)
    const desde = sumarDias(hoy, i * 7)
    semanas.push({ desde, hasta: sumarDias(desde, 6), inicio: arrastre, entra, sale, fin: finSemana, entradas, salidas })
    if (finSemana < 0 && primeraEnRojo == null) primeraEnRojo = i
    arrastre = finSemana
  }

  return {
    hoy,
    saldoInicial,
    cuentas: cuentas.sort((a, b) => b.saldo - a.saldo || a.nombre.localeCompare(b.nombre)),
    semanas,
    vencido: { total: centavos(vencidoTotal), cantidad: vencidoCant, contado: contarVencido },
    fudo: { semanal: fudoSemanal, locales },
    clientes: {
      total: centavos(clientes.reduce((s, l) => s + l.importe, 0)),
      lineas: clientes.sort((a, b) => b.importe - a.importe),
    },
    primeraEnRojo,
  }
}
