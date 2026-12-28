// Liquidación semanal simple (18-12). La base reparte de verdad (liquidacion_registrar);
// acá están la semana y la vista previa del modal, que tienen que dar lo mismo.

/** El lunes de la semana de una fecha 'YYYY-MM-DD' (la semana va de lunes a domingo). */
export function lunesDe(fecha: string): string {
  const d = new Date(`${fecha}T12:00:00Z`)
  const dia = d.getUTCDay() // 0 domingo … 6 sábado
  d.setUTCDate(d.getUTCDate() - (dia === 0 ? 6 : dia - 1))
  return d.toISOString().slice(0, 10)
}

export function sumarDias(fecha: string, n: number): string {
  const d = new Date(`${fecha}T12:00:00Z`)
  d.setUTCDate(d.getUTCDate() + n)
  return d.toISOString().slice(0, 10)
}

const dm = (f: string) => `${f.slice(8, 10)}/${f.slice(5, 7)}`

/** «del 14 al 20/12», o «del 28/12 al 3/1» si cambia el mes. */
export function textoSemana(desde: string): string {
  const hasta = sumarDias(desde, 6)
  return desde.slice(5, 7) === hasta.slice(5, 7)
    ? `del ${Number(desde.slice(8, 10))} al ${dm(hasta)}`
    : `del ${dm(desde)} al ${dm(hasta)}`
}

const centavos = (n: number) => Math.round(n * 100) / 100

export interface CompraPendiente {
  gastoId: string
  fecha: string
  saldo: number
}

/**
 * 22-12: lo que hay que pagar de las compras elegidas, ya descontado lo que el local tenía a
 * favor (la base usa ese saldo primero y solo en lo elegido).
 */
export function aPagarElegido(compras: CompraPendiente[], elegidas: Set<string>, aFavor: number): number {
  const elegido = compras.filter(c => elegidas.has(c.gastoId)).reduce((s, c) => s + Math.max(c.saldo, 0), 0)
  return centavos(Math.max(elegido - Math.max(aFavor, 0), 0))
}

/** 23-12 (Ceci): las compras hechas entre dos fechas, con los dos extremos incluidos. */
export function comprasEntre(compras: CompraPendiente[], desde: string, hasta: string): Set<string> {
  return new Set(compras.filter(c => c.fecha >= desde && c.fecha <= hasta).map(c => c.gastoId))
}

/**
 * 22-12 (Nico): la transferencia que completa lo que no cubre el efectivo rendido.
 * Sin Mercado Pago ni banco del local no hay de dónde transferir: 0 (QA 21-12).
 */
export function transferenciaSugerida(aPagar: number, efectivo: number, puedeTransferir = true): number {
  if (!puedeTransferir) return 0
  return centavos(Math.max(aPagar - Math.max(efectivo, 0), 0))
}

/**
 * Qué pasa con lo que rinde el local: primero se usa lo que tenía a favor, y lo
 * que se paga de más queda a favor para la semana siguiente.
 * aPagar ya viene neto del saldo a favor (liquidacion_semana).
 */
export function previsualizar({ aPagar, efectivo, transferencia }: { aPagar: number; efectivo: number; transferencia: number }) {
  const total = centavos(Math.max(efectivo, 0) + Math.max(transferencia, 0))
  const deuda = centavos(Math.max(aPagar, 0))
  return {
    total,
    cubre: centavos(Math.min(total, deuda)),
    queda: centavos(Math.max(deuda - total, 0)),
    aFavor: centavos(Math.max(total - deuda, 0)),
  }
}

// Doble control con Posberry (T10, 22-12): lo que el local cargó en Fudo como compra a la
// fábrica contra lo que la fábrica le facturó en Posberry esa semana. Avisa, no bloquea.

/** Más de 1% de diferencia sobre lo de Fudo es para revisar. */
export const UMBRAL_CONTROL_POSBERRY = 0.01

export interface ControlPosberry {
  fudo: number
  posberry: number
  /** Posberry − Fudo. */
  diferencia: number
  /** La diferencia sobre lo de Fudo, en %, con un decimal; null si Fudo es 0. */
  porcentaje: number | null
  avisar: boolean
}

export function controlPosberry(fudo: number, facturas: { total: number; es_nc: boolean }[]): ControlPosberry {
  const c = (n: number) => Math.round(n * 100) / 100
  const posberry = c(facturas.reduce((s, f) => s + (f.es_nc ? -1 : 1) * Number(f.total), 0))
  const base = c(fudo)
  const diferencia = c(posberry - base)
  const avisar = base === 0 ? Math.abs(posberry) >= 0.01 : Math.abs(diferencia) > Math.abs(base) * UMBRAL_CONTROL_POSBERRY
  return {
    fudo: base,
    posberry,
    diferencia,
    porcentaje: base === 0 ? null : Math.round((diferencia / base) * 1000) / 10,
    avisar,
  }
}

// T12 (Nico, 22-12): qué se compara, qué locales faltan y el mismo control por mes.

/** De lo que el local cargó, lo que tiene que estar en Posberry: ni los churros ni lo comprado a otro local. */
export function comparableConPosberry(compras: { monto: number; origen: string }[]): number {
  return centavos(compras.filter(c => c.origen === 'fabrica').reduce((s, c) => s + c.monto, 0))
}

type FacturaControl = { total: number; es_nc: boolean }

/** Los locales a los que la fábrica les facturó y que no están en la liquidación porque no cargaron nada en Fudo. */
export function localesSinCompras(enTabla: string[], posberry: Record<string, FacturaControl[]>, fabrica: string): { local: string; total: number }[] {
  return Object.entries(posberry)
    .filter(([local]) => local !== fabrica && !enTabla.includes(local))
    .map(([local, facturas]) => ({ local, total: controlPosberry(0, facturas).posberry }))
    .filter(l => l.total !== 0)
    .sort((a, b) => b.total - a.total)
}

export interface ControlLocal extends ControlPosberry { local: string }
export interface ControlMes { filas: ControlLocal[]; total: ControlPosberry }

/** Venta del mayorista = compra de la sucursal, por el total de los comprobantes. Los que no cargaron nada también se ven. */
export function controlCruzado(locales: string[], fudo: Record<string, number>, posberry: Record<string, FacturaControl[]>): ControlMes {
  const filas = locales.map(local => ({ local, ...controlPosberry(fudo[local] ?? 0, posberry[local] ?? []) }))
  return {
    filas,
    total: controlPosberry(filas.reduce((s, f) => s + f.fudo, 0), locales.flatMap(l => posberry[l] ?? [])),
  }
}
