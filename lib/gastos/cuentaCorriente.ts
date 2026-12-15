// Cuenta corriente de clientes (20261214100000): qué facturas cancela un cobro.
// Misma regla que los pagos a proveedores (repartir): primero las NC enteras,
// después de la más vieja a la más nueva. Lo que sobra queda a cuenta.
// (Se repite acá la regla de repartir: los tests de Node no resuelven imports
// entre módulos .ts sin extensión.)

interface Item { id: string; esNc: boolean; saldo: number; fecha: string }

function repartir(items: Item[], importe: number): { id: string; monto: number }[] {
  const orden = [...items].sort((a, b) => Number(b.esNc) - Number(a.esNc) || a.fecha.localeCompare(b.fecha) || a.id.localeCompare(b.id))
  let disp = centavos(importe)
  const out: { id: string; monto: number }[] = []
  for (const i of orden) {
    if (i.esNc) {
      out.push({ id: i.id, monto: -i.saldo })
      disp = centavos(disp + i.saldo)
    } else {
      const monto = centavos(Math.min(i.saldo, Math.max(disp, 0)))
      out.push({ id: i.id, monto })
      disp = centavos(disp - monto)
    }
  }
  return out
}

/** Unidad que cobra al mayorista (lo confirmó Nico el 15-12): viene elegida en el cobro. */
export const UNIDAD_MAYORISTA = 'YA! FABRICA'

export interface FacturaPendiente {
  id: string
  tipo: string
  es_nc: boolean
  punto_venta: number | null
  numero: number | null
  fecha: string
  total: number
  /** Positivo en una factura; negativo en una NC (lo que queda a favor). */
  pendiente: number
  dias: number
}

export interface AplicacionCobro {
  facturaId: string
  /** Una NC va en negativo. */
  monto: number
}

const centavos = (n: number) => Math.round(n * 100) / 100

/** «FCA 0008-00002077». */
export function comprobanteTexto(f: Pick<FacturaPendiente, 'tipo' | 'punto_venta' | 'numero'>): string {
  const nombres: Record<string, string> = { FCA: 'Factura A', FCB: 'Factura B', FCC: 'Factura C', NCA: 'NC A', NCB: 'NC B', NCC: 'NC C', NCP: 'NC sin factura', NDA: 'Nota de débito A', NDB: 'Nota de débito B', PSP: 'Sin factura' }
  const pv = f.punto_venta != null ? String(f.punto_venta).padStart(4, '0') : null
  const nro = f.numero != null ? String(f.numero).padStart(8, '0') : null
  return [nombres[f.tipo] ?? f.tipo, pv && nro ? `${pv}-${nro}` : nro].filter(Boolean).join(' ')
}

/**
 * Reparte un cobro entre las facturas elegidas. Si lo elegido son solo NC (o las NC
 * superan a las facturas), las NC no se aplican: una NC va junto con una factura.
 */
export function aplicacionesCobro(
  facturas: FacturaPendiente[],
  elegidas: ReadonlySet<string>,
  importe: number,
): { aplicaciones: AplicacionCobro[]; aCuenta: number } {
  const items: Item[] = facturas
    .filter(f => elegidas.has(f.id) && f.pendiente !== 0)
    .map(f => ({ id: f.id, esNc: f.pendiente < 0, saldo: Math.abs(f.pendiente), fecha: f.fecha }))
  let lista = repartir(items, Math.max(importe, 0)).filter(a => a.monto !== 0).map(a => ({ facturaId: a.id, monto: a.monto }))
  const suma = centavos(lista.reduce((s, a) => s + a.monto, 0))
  if (suma <= 0) {
    // Sin una factura que reciba plata, las NC no se usan.
    lista = []
  }
  const aplicado = centavos(lista.reduce((s, a) => s + a.monto, 0))
  return { aplicaciones: lista, aCuenta: centavos(Math.max(importe, 0) - aplicado) }
}

/** Las facturas que se proponen al cobrar: todas las pendientes (y las NC a favor). */
export function propuestaInicial(facturas: FacturaPendiente[]): Set<string> {
  return new Set(facturas.filter(f => f.pendiente !== 0).map(f => f.id))
}
