// T7 del plan de cierre: la lista de Gastos (con los filtros aplicados) a un CSV
// que Excel en castellano abre bien: BOM (tildes), separador «;» y coma decimal.
// Las notas de crédito van en negativo, así las sumas de Excel dan lo mismo que la app.

import type { GastoFila, OrigenGasto } from './modelo'

const redondear = (n: number) => Math.round(n * 100) / 100

export const ORIGEN_TEXTO: Record<OrigenGasto, string> = {
  manual: 'Cargado acá',
  factura: 'Factura de Compras',
  fudo: 'Fudo',
  local: 'Cargado por el local',
  recurrente: 'Que se repite',
}

// Los mismos textos que TIPOS_COMPROBANTE (carga.ts); copiados para que el módulo no importe nada y lo corra el test.
const COMPROBANTE_TEXTO: Record<string, string> = {
  A: 'Factura A', B: 'Factura B', C: 'Factura C', NC: 'Nota de crédito', ticket: 'Ticket', sin_factura: 'Sin factura',
}

export const COLUMNAS_CSV = [
  'Fecha', 'Mes', 'Local', 'Proveedor', 'Cuenta', 'Comprobante', 'Neto', 'IVA', 'Total', 'Estado', 'Pagado', 'Saldo', 'Origen',
] as const

type FilaCsv = Pick<GastoFila,
  'fecha' | 'periodo' | 'local' | 'proveedor_nombre' | 'fudo_proveedor' | 'cuenta' | 'cuenta_nombre' | 'comprobante_tipo'
  | 'comprobante_numero' | 'neto' | 'iva_21' | 'iva_10_5' | 'iva_27' | 'monto' | 'estado' | 'pagado' | 'saldo' | 'origen'
  | 'signo' | 'uso_gastos'>

const campo = (v: string | number | null | undefined) => {
  if (v == null || v === '') return ''
  if (typeof v === 'number') return redondear(v).toFixed(2).replace('.', ',')
  return /[;"\n\r]/.test(v) ? `"${v.replace(/"/g, '""')}"` : v
}
export const lineaCsv = (vs: (string | number | null | undefined)[]) => vs.map(campo).join(';')
const BOM = '﻿'

/** dd/mm/aaaa: Excel lo toma como fecha. */
const fechaCsv = (f: string | null) => (f && /^\d{4}-\d{2}-\d{2}/.test(f) ? `${f.slice(8, 10)}/${f.slice(5, 7)}/${f.slice(0, 4)}` : f)

export function encabezadoCsv(): string {
  return BOM + lineaCsv([...COLUMNAS_CSV]) + '\r\n'
}

/** Las filas de un bloque, sin encabezado (la ruta las manda de a 1000). */
export function filasCsv(filas: FilaCsv[]): string {
  let out = ''
  for (const g of filas) {
    const s = g.signo === -1 ? -1 : 1
    const num = (v: number | null) => (v == null ? null : s * Number(v))
    const iva = g.iva_21 == null && g.iva_10_5 == null && g.iva_27 == null
      ? null
      : Number(g.iva_21 ?? 0) + Number(g.iva_10_5 ?? 0) + Number(g.iva_27 ?? 0)
    const comprobante = [g.comprobante_tipo ? COMPROBANTE_TEXTO[g.comprobante_tipo] ?? g.comprobante_tipo : null, g.comprobante_numero]
      .filter(Boolean).join(' ')
    const estado = g.uso_gastos === 'solo_iva' && g.estado !== 'Anulado' ? 'Solo IVA' : g.estado
    out += lineaCsv([
      fechaCsv(g.fecha),
      // Sin mes propio (los de Fudo), el de la fecha: lo mismo que muestra la app (periodoDe).
      g.periodo || (g.fecha ?? '').slice(0, 7) || null,
      g.local,
      g.proveedor_nombre ?? g.fudo_proveedor,
      g.cuenta ? `${g.cuenta} ${g.cuenta_nombre ?? ''}`.trim() : 'Sin clasificar',
      comprobante,
      num(g.neto),
      num(iva),
      num(g.monto),
      estado,
      num(g.pagado),
      num(g.saldo),
      g.origen ? ORIGEN_TEXTO[g.origen as OrigenGasto] ?? g.origen : null,
    ]) + '\r\n'
  }
  return out
}
