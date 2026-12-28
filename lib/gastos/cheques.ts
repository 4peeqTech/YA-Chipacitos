// Cheques (G6). Espeja las reglas de pagos_registrar y cheques_marcar para
// avisar antes de guardar; la base valida y decide. Si cambia una, cambia la
// otra (y cheques.test.mjs).

import type { Database } from '@/lib/database.types'

export type ChequeFila = Database['public']['Views']['v_cheques']['Row']
export type EstadoCheque = 'entregado' | 'debitado' | 'en_cartera' | 'endosado' | 'depositado' | 'rechazado' | 'anulado'

export const esPropio = (tipo: string | null) => tipo === 'propio' || tipo === 'echeq_propio'
export const tipoTexto = (tipo: string | null) => (tipo === 'echeq_propio' || tipo === 'echeq_terceros' ? 'E-Cheq' : 'Cheque')

/** Un cheque propio que se carga al pagar. La emisión es la fecha del pago. */
export interface ChequeNuevo {
  numero: string
  fechaCobro: string
  importe: number | null
}

const centavos = (n: number) => Math.round(n * 100) / 100

export function totalCheques(cheques: { importe: number | null }[]): number {
  return centavos(cheques.reduce((s, c) => s + (c.importe ?? 0), 0))
}

/**
 * R3: un cheque por cuota, con su fecha y su importe. `aPagar` es lo que va en cheques: si es menos que
 * las cuotas (saldo a favor o notas de crédito), la diferencia se descuenta de la más vieja. Una cuota
 * vencida se cobra el día del pago: un cheque no puede cobrarse antes de emitirse.
 * `cuota` identifica de cuál es: el número que se escribe queda en ese cheque aunque se marquen otras.
 */
export function chequesPorCuota(cuotas: { gastoId: string; nro: number; vence: string; saldo: number }[], aPagar: number, fechaPago: string): { cuota: string; fechaCobro: string; importe: number }[] {
  let descuento = centavos(cuotas.reduce((s, c) => s + c.saldo, 0) - aPagar)
  return cuotas.flatMap(c => {
    const menos = Math.min(Math.max(descuento, 0), c.saldo)
    descuento = centavos(descuento - menos)
    const importe = centavos(c.saldo - menos)
    return importe > 0 ? [{ cuota: `${c.gastoId}:${c.nro}`, fechaCobro: c.vence < fechaPago ? fechaPago : c.vence, importe }] : []
  })
}

/** El primer problema de los cheques propios de un pago, o null. */
export function validarChequesPropios(cheques: ChequeNuevo[], fechaPago: string): string | null {
  if (cheques.length === 0) return 'Cargá los cheques que entregás.'
  const vistos = new Set<string>()
  for (const c of cheques) {
    const n = c.numero.trim()
    if (!n) return 'Poné el número de cada cheque.'
    if (!(c.importe != null && c.importe > 0)) return `El importe del cheque N° ${n} tiene que ser mayor que cero.`
    if (!c.fechaCobro) return `Poné la fecha de cobro del cheque N° ${n}.`
    if (fechaPago && c.fechaCobro < fechaPago) return `La fecha de cobro del cheque N° ${n} no puede ser anterior al pago.`
    if (vistos.has(n)) return `El cheque N° ${n} está dos veces.`
    vistos.add(n)
  }
  return null
}

/** Cheques de terceros elegidos contra lo que hay que pagar: el sobrante queda a favor del proveedor. */
export function resumenTerceros(importes: number[], aPagar: number): { elegido: number; aFavor: number; falta: number } {
  const elegido = centavos(importes.reduce((s, i) => s + i, 0))
  return { elegido, aFavor: centavos(Math.max(elegido - aPagar, 0)), falta: centavos(Math.max(aPagar - elegido, 0)) }
}

function sumarDias(fecha: string, n: number): string {
  const d = new Date(`${fecha}T12:00:00Z`)
  d.setUTCDate(d.getUTCDate() + n)
  return d.toISOString().slice(0, 10)
}

/**
 * Propios a vencer: arriba los que se cobran en los próximos 7 días (y los que
 * ya pasaron sin marcarse), después el resto por día. Totales por día y por cuenta.
 */
export function agruparPropios<T extends { id: string; fecha_cobro: string; importe: number; cuenta_nombre: string | null }>(cheques: T[], hoy: string) {
  const orden = [...cheques].sort((a, b) => a.fecha_cobro.localeCompare(b.fecha_cobro) || a.id.localeCompare(b.id))
  const limite = sumarDias(hoy, 7)
  const pronto = orden.filter(c => c.fecha_cobro <= limite)
  const dias = new Map<string, T[]>()
  for (const c of orden.filter(c => c.fecha_cobro > limite)) dias.set(c.fecha_cobro, [...(dias.get(c.fecha_cobro) ?? []), c])
  const cuentas = new Map<string, number>()
  for (const c of orden) cuentas.set(c.cuenta_nombre ?? '—', centavos((cuentas.get(c.cuenta_nombre ?? '—') ?? 0) + c.importe))
  return {
    pronto,
    totalPronto: totalCheques(pronto),
    dias: [...dias.entries()].map(([fecha, cs]) => ({ fecha, total: totalCheques(cs), cheques: cs })),
    porCuenta: [...cuentas.entries()].sort((a, b) => b[1] - a[1] || a[0].localeCompare(b[0])),
    total: totalCheques(orden),
  }
}
