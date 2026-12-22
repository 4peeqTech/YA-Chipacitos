// Resumen por local, por mes y sin IVA (T12, respuestas de Nico del 22-12): qué mes se
// abre, el IVA de las ventas de los locales con Fudo y las compras a la fábrica.
// Autocontenido para que lo corra node --test sin compilar.

import type { FilaCosto } from './estadoResultados'

/** El último mes cerrado; si no hay ninguno, el anterior al de hoy. */
export function mesInicial(cerrados: string[], hoy: string): string {
  if (cerrados.length > 0) return [...cerrados].sort().at(-1)!
  const [a, m] = hoy.split('-').map(Number)
  return new Date(Date.UTC(a, m - 2, 1)).toISOString().slice(0, 7)
}

/** Las fechas de un mes 'AAAA-MM'. El mes en curso llega hasta hoy: es parcial. null si no es un mes o no empezó. */
export function rangoDelMes(mes: string, hoy: string): { desde: string; hasta: string; parcial: boolean } | null {
  if (!/^\d{4}-(0[1-9]|1[0-2])$/.test(mes) || mes > hoy.slice(0, 7)) return null
  const desde = `${mes}-01`
  if (mes === hoy.slice(0, 7)) return { desde, hasta: hoy, parcial: true }
  const [a, m] = mes.split('-').map(Number)
  return { desde, hasta: new Date(Date.UTC(a, m, 0)).toISOString().slice(0, 10), parcial: false }
}

const centavos = (n: number) => Math.round(n * 100) / 100

export interface IvaVentas { iva: number; comprobantes: number }

/** El IVA de los comprobantes de un local (fudo_comprobantes guarda las NC en positivo). Sin ninguno, null: no es 0, no se sabe. */
export function sumarIvaVentas(filas: { tipo: string; iva: number | string }[]): IvaVentas | null {
  if (filas.length === 0) return null
  return {
    iva: centavos(filas.reduce((s, f) => s + (f.tipo.startsWith('NC') ? -1 : 1) * Number(f.iva), 0)),
    comprobantes: filas.length,
  }
}

/** Regla A: a lo cobrado se le saca solo el IVA que figura en los comprobantes. */
export function ventasSinIva(cobrado: number, iva: IvaVentas | null): number {
  return centavos(cobrado - (iva?.iva ?? 0))
}

/** La cuenta de las compras a la fábrica del plan de Nico. */
const CUENTA_COMPRAS = '5.1.04.01'

export interface FilaCostoGasto extends FilaCosto { gasto_id: string | null }

/**
 * Cambia lo que cada local cargó en Fudo como compra a la fábrica por lo que la fábrica le
 * facturó en Posberry. Lo comprado a la churrería o a otro local se conserva. Un local sin
 * cliente vinculado no tiene con qué reemplazar: queda lo de Fudo.
 */
export function conComprasDePosberry(
  filas: FilaCostoGasto[],
  origenes: Record<string, string>,
  compras: Record<string, { importe: number }>,
  vinculados: string[],
): FilaCosto[] {
  const conPosberry = new Set(vinculados)
  const quedan: FilaCosto[] = filas.filter(f =>
    f.uso_gastos !== 'compra_interna' || !f.unidad || !conPosberry.has(f.unidad)
    || (origenes[f.gasto_id ?? ''] ?? 'fabrica') !== 'fabrica')
  const nuevas = Object.entries(compras).map(([unidad, c]): FilaCosto => ({ unidad, cuenta: CUENTA_COMPRAS, uso_gastos: 'compra_interna', costo: c.importe }))
  return [...quedan, ...nuevas]
}
