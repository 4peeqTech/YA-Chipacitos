// Cuenta corriente de clientes (20261214100000): qué facturas cancela un cobro.
// Primero las NC (hasta lo que absorben las facturas), después de la factura más
// vieja a la más nueva. Lo que sobra queda a cuenta.
// (Se repite acá la regla de repartir: los tests de Node no resuelven imports
// entre módulos .ts sin extensión.)

interface Item { id: string; esNc: boolean; saldo: number; fecha: string }

function repartir(items: Item[], importe: number): { id: string; monto: number }[] {
  const orden = [...items].sort((a, b) => Number(b.esNc) - Number(a.esNc) || a.fecha.localeCompare(b.fecha) || a.id.localeCompare(b.id))
  const ncs = orden.filter(i => i.esNc)
  const facturas = orden.filter(i => !i.esNc)
  // Las facturas reciben el importe más todas las NC; después, las NC se usan
  // solo hasta lo que las facturas absorben (una NC más grande se usa en parte).
  let disp = centavos(importe + ncs.reduce((s, n) => s + n.saldo, 0))
  const aFacturas = facturas.map(i => {
    const monto = centavos(Math.min(i.saldo, Math.max(disp, 0)))
    disp = centavos(disp - monto)
    return { id: i.id, monto }
  })
  let usarNc = Math.min(ncs.reduce((s, n) => s + n.saldo, 0), aFacturas.reduce((s, a) => s + a.monto, 0))
  const aNcs = ncs.map(n => {
    const monto = centavos(Math.min(n.saldo, Math.max(usarNc, 0)))
    usarNc = centavos(usarNc - monto)
    return { id: n.id, monto: -monto }
  })
  // Si las NC no alcanzan a cubrir, las facturas reciben solo lo que entra del importe.
  const total = centavos(aFacturas.reduce((s, a) => s + a.monto, 0) + aNcs.reduce((s, a) => s + a.monto, 0))
  if (total > importe) {
    let sobra = centavos(total - importe)
    for (let k = aFacturas.length - 1; k >= 0 && sobra > 0; k--) {
      const baja = Math.min(aFacturas[k].monto, sobra)
      aFacturas[k].monto = centavos(aFacturas[k].monto - baja)
      sobra = centavos(sobra - baja)
    }
  }
  return [...aNcs, ...aFacturas]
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
  const nombres: Record<string, string> = { FCA: 'Factura A', FCB: 'Factura B', FCC: 'Factura C', NCA: 'NC A', NCB: 'NC B', NCC: 'NC C', NCP: 'NC sin factura', NDA: 'Nota de débito A', NDB: 'Nota de débito B', PSP: 'Comprobante sin factura' }
  const pv = f.punto_venta != null ? String(f.punto_venta).padStart(4, '0') : null
  const nro = f.numero != null ? String(f.numero).padStart(8, '0') : null
  return [nombres[f.tipo] ?? f.tipo, pv && nro ? `${pv}-${nro}` : nro].filter(Boolean).join(' ')
}

/**
 * Reparte un cobro entre las facturas elegidas. Una NC va junto con una factura:
 * se usa hasta lo que las facturas absorben (sin facturas, no se usa).
 */
export function aplicacionesCobro(
  facturas: FacturaPendiente[],
  elegidas: ReadonlySet<string>,
  importe: number,
): { aplicaciones: AplicacionCobro[]; aCuenta: number } {
  const items: Item[] = facturas
    .filter(f => elegidas.has(f.id) && aplicable(f))
    .map(f => ({ id: f.id, esNc: f.es_nc, saldo: Math.abs(f.pendiente), fecha: f.fecha }))
  const lista = repartir(items, Math.max(importe, 0)).filter(a => a.monto !== 0).map(a => ({ facturaId: a.id, monto: a.monto }))
  const aplicado = centavos(lista.reduce((s, a) => s + a.monto, 0))
  return { aplicaciones: lista, aCuenta: centavos(Math.max(importe, 0) - aplicado) }
}

/** Las facturas que se proponen al cobrar: todas las pendientes (y las NC a favor). */
export function propuestaInicial(facturas: FacturaPendiente[]): Set<string> {
  return new Set(facturas.filter(aplicable).map(f => f.id))
}

/**
 * Se le puede aplicar un cobro: una factura que debe algo, o una NC con saldo a favor.
 * Una factura con pendiente negativo (cobrada acá y también en Posberry) no: se revisa.
 */
export function aplicable(f: Pick<FacturaPendiente, 'es_nc' | 'pendiente'>): boolean {
  return f.es_nc ? f.pendiente < 0 : f.pendiente > 0
}
