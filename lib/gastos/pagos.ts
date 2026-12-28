// Pagos (G5): un pago, varias aplicaciones. Espeja el reparto automático de
// pagos_registrar para mostrarlo antes de guardar; la base valida y decide.
// Si cambia una, cambia la otra (y pagos.test.mjs).

import type { TipoForma } from './formas'

/** Cuenta para elegir al pagar (cuentas_para_pagar). */
export interface CuentaPago {
  id: string
  nombre: string
  tipo: string
  unidad: string | null
  /** El último ajuste de saldo: un pago con fecha anterior cambia el saldo desde ahí. */
  ultimoAjuste: string | null
  /** G8: día de cierre de una tarjeta (cuotas desde el mismo mes si se compra antes). */
  diaCierre: number | null
}

export interface FormaPago {
  nombre: string
  tipo: TipoForma
}

/** Un renglón de la agenda (gastos_agenda): un vencimiento con saldo. La NC, en negativo. */
export interface AgendaFila {
  gastoId: string
  nro: number
  vence: string
  importe: number
  saldoGasto: number
  esNc: boolean
  vencido: boolean
  fecha: string
  local: string
  proveedorId: string | null
  proveedor: string
  titulo: string | null
  comprobante: string | null
  formaPago: string | null
  origen: string | null
  estado: string
  debitoCuentaId: string | null
  debitoCuenta: string | null
}

export interface ItemPago {
  gastoId: string
  esNc: boolean
  /** Lo que falta (siempre en positivo; en una NC, lo que queda por aplicar). */
  saldo: number
  /** Vencimiento más próximo con saldo. */
  vence: string
  fecha: string
}

export interface Aplicacion {
  gastoId: string
  /** Lo que se aplica. Una NC va en negativo. */
  monto: number
  /** Lo que le falta al gasto después del pago. */
  queda: number
}

const centavos = (n: number) => Math.round(n * 100) / 100

function ordenar(items: ItemPago[]): ItemPago[] {
  return [...items].sort((a, b) =>
    Number(b.esNc) - Number(a.esNc)
    || a.vence.localeCompare(b.vence)
    || a.fecha.localeCompare(b.fecha)
    || a.gastoId.localeCompare(b.gastoId))
}

/** Una cuota con saldo de un gasto (gastos_vencimientos_saldo / gastos_agenda). */
export interface CuotaPendiente { nro: number; vence: string; saldo: number }

/**
 * R3: la base aplica lo pagado de la cuota más vieja a la más nueva, así que lo que se elige es
 * cuántas, contando desde la más vieja. Siempre al menos una. Por gasto: `marcadas[gastoId]`.
 */
export function cuantasCuotas(item: { gastoId: string; cuotas?: CuotaPendiente[] }, marcadas: Record<string, number>): number {
  return Math.min(Math.max(marcadas[item.gastoId] ?? 1, 1), item.cuotas?.length || 1)
}

/** El gasto está en cuotas, aunque ya le quede una sola por pagar. */
export function estaPartido(item: { cuotas?: CuotaPendiente[] }): boolean {
  return !!item.cuotas && (item.cuotas.length > 1 || (item.cuotas[0]?.nro ?? 1) > 1)
}

/** Los mismos gastos con el saldo de sus cuotas marcadas: es lo que se reparte y se paga. */
export function conCuotas<T extends ItemPago & { cuotas?: CuotaPendiente[] }>(items: T[], marcadas: Record<string, number>): T[] {
  return items.map(i => (i.esNc || !i.cuotas || i.cuotas.length < 2 ? i : {
    ...i,
    saldo: centavos(i.cuotas.slice(0, cuantasCuotas(i, marcadas)).reduce((s, c) => s + c.saldo, 0)),
    vence: i.cuotas[0].vence,
  }))
}

/** Las cuotas marcadas de todas las facturas, por vencimiento (un gasto sin cuotas es una sola). */
export function cuotasAPagar(items: (ItemPago & { cuotas?: CuotaPendiente[] })[], marcadas: Record<string, number>): (CuotaPendiente & { gastoId: string })[] {
  return items.filter(i => !i.esNc)
    .flatMap(i => (i.cuotas && i.cuotas.length > 1 ? i.cuotas.slice(0, cuantasCuotas(i, marcadas)) : [{ nro: i.cuotas?.[0]?.nro ?? 1, vence: i.vence, saldo: i.saldo }])
      .map(c => ({ gastoId: i.gastoId, nro: c.nro, vence: c.vence, saldo: c.saldo })))
    .sort((a, b) => a.vence.localeCompare(b.vence) || a.gastoId.localeCompare(b.gastoId) || a.nro - b.nro)
}

export const claveVencimiento = (f: { gastoId: string; nro: number }) => `${f.gastoId}:${f.nro}`

/** Tildar una cuota en la agenda tilda las anteriores del mismo gasto; destildarla saca las que siguen. */
export function alternarVencimiento<T extends { gastoId: string; nro: number; vence: string }>(filas: T[], elegidas: Set<string>, f: T): Set<string> {
  const cuotas = filas.filter(x => x.gastoId === f.gastoId).sort((a, b) => a.vence.localeCompare(b.vence) || a.nro - b.nro).map(claveVencimiento)
  const i = cuotas.indexOf(claveVencimiento(f))
  const n = new Set(elegidas)
  if (n.has(cuotas[i])) cuotas.slice(i).forEach(c => n.delete(c))
  else cuotas.slice(0, i + 1).forEach(c => n.add(c))
  return n
}

/** Lo que hay que pagar por lo elegido: las facturas menos las notas de crédito. */
export function totalAPagar(items: ItemPago[]): number {
  return centavos(items.reduce((s, i) => s + (i.esNc ? -i.saldo : i.saldo), 0))
}

/**
 * «A pagar» de la agenda (21-12): las deudas menos las NC, pero una NC solo baja lo que se le debe
 * a su mismo proveedor, y hasta esa deuda: es lo único con lo que se puede usar. Una NC sin proveedor
 * no resta (un gasto sin proveedor se paga solo, ver mismoProveedor).
 */
export function aPagarAgenda(filas: { importe: number; esNc: boolean; proveedorId: string | null }[]): { total: number; descontado: number } {
  const deuda = new Map<string, number>()
  const favor = new Map<string, number>()
  let total = 0
  for (const f of filas) {
    if (!f.esNc) {
      total += f.importe
      if (f.proveedorId) deuda.set(f.proveedorId, (deuda.get(f.proveedorId) ?? 0) + f.importe)
    } else if (f.proveedorId) {
      favor.set(f.proveedorId, (favor.get(f.proveedorId) ?? 0) + Math.abs(f.importe))
    }
  }
  let descontado = 0
  for (const [prov, nc] of favor) descontado += Math.min(nc, Math.max(deuda.get(prov) ?? 0, 0))
  descontado = centavos(descontado)
  return { total: centavos(total - descontado), descontado }
}

/**
 * Reparte lo que se paga (más el saldo a favor que se usa): primero las NC
 * enteras, después de lo que vence antes a lo que vence después.
 */
export function repartir(items: ItemPago[], importe: number, aFavor: number): { aplicaciones: Aplicacion[]; sobra: number } {
  let disp = centavos(importe + aFavor)
  const aplicaciones: Aplicacion[] = []
  for (const i of ordenar(items)) {
    if (i.esNc) {
      aplicaciones.push({ gastoId: i.gastoId, monto: -i.saldo, queda: 0 })
      disp = centavos(disp + i.saldo)
    } else {
      const monto = centavos(Math.min(i.saldo, Math.max(disp, 0)))
      aplicaciones.push({ gastoId: i.gastoId, monto, queda: centavos(i.saldo - monto) })
      disp = centavos(disp - monto)
    }
  }
  return { aplicaciones, sobra: Math.max(disp, 0) }
}

/** Lo elegido en la agenda va de a vencimientos: la regla de proveedor se mira por gasto. */
export function mismoProveedorPorGasto(filas: { gastoId: string; proveedorId: string | null }[]): boolean {
  return mismoProveedor([...new Map(filas.map(f => [f.gastoId, { proveedorId: f.proveedorId }])).values()])
}

/** Un pago es de un solo proveedor; un gasto sin proveedor se paga solo. */
export function mismoProveedor(items: { proveedorId: string | null }[]): boolean {
  if (items.length === 0) return false
  if (items.some(i => i.proveedorId == null)) return items.length === 1
  return new Set(items.map(i => i.proveedorId)).size === 1
}
