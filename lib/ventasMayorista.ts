// Ventas del mayorista (YA! FABRICA) para el Resumen por local (21-12): las facturas de
// venta de Posberry del mes, que ya se importan para la cuenta corriente de clientes.
//
// T12 (Nico, 22-12): van sin IVA, y las compras de cada local a la fábrica salen de estas
// mismas facturas (clientes.local). Regla A (Santi): se saca solo el IVA que figura en una
// factura fiscal; lo que no tiene factura va completo. Nunca se divide por 1,21.

export interface FacturaVentaResumen {
  tipo: string
  neto: number | string
  total: number | string
  es_nc: boolean
  anulada: boolean
  /** El local al que está vinculado el cliente «Suc. …»; null si es un cliente de afuera. */
  local: string | null
}

export interface VentasMayorista {
  total: number
  aClientes: number
  aLocales: number
  /** Facturas (sin las notas de crédito). */
  facturas: number
  /** Lo facturado a «Suc. Fábrica», la propia fábrica. Falta que Ceci diga qué es: por ahora va aparte y no suma. */
  propias: number
}

export interface CompraFabrica { importe: number; facturas: number }

const centavos = (n: number) => Math.round(n * 100) / 100

/** Comprobantes sin factura: Posberry les desglosa impuestos, pero no hay IVA facturado. */
const SIN_FACTURA = ['PSP', 'NCP']

/** El importe con la regla A; la NC resta. */
export function importeSinIva(f: Pick<FacturaVentaResumen, 'tipo' | 'neto' | 'total' | 'es_nc'>): number {
  return (f.es_nc ? -1 : 1) * Number(SIN_FACTURA.includes(f.tipo) ? f.total : f.neto)
}

/** Las anuladas no cuentan. Sin nada que sumar, null. */
export function sumarVentasMayorista(filas: FacturaVentaResumen[], fabrica: string): VentasMayorista | null {
  let aClientes = 0
  let aLocales = 0
  let propias = 0
  let facturas = 0
  let hay = false
  for (const f of filas) {
    if (f.anulada) continue
    hay = true
    const importe = importeSinIva(f)
    if (f.local === fabrica) { propias += importe; continue }
    if (f.local) aLocales += importe; else aClientes += importe
    if (!f.es_nc) facturas++
  }
  if (!hay) return null
  aClientes = centavos(aClientes)
  aLocales = centavos(aLocales)
  return { total: centavos(aClientes + aLocales), aClientes, aLocales, facturas, propias: centavos(propias) }
}

/** Lo que cada local le compró a la fábrica: la otra cara de `aLocales`. */
export function comprasALaFabrica(filas: FacturaVentaResumen[], fabrica: string): Record<string, CompraFabrica> {
  const r: Record<string, CompraFabrica> = {}
  for (const f of filas) {
    if (f.anulada || !f.local || f.local === fabrica) continue
    const c = (r[f.local] ??= { importe: 0, facturas: 0 })
    c.importe = centavos(c.importe + importeSinIva(f))
    if (!f.es_nc) c.facturas++
  }
  return r
}
