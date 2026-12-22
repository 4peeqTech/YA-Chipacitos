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
