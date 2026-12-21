// Ventas del mayorista (YA! FABRICA) para el Resumen por local (21-12): todas las
// facturas de venta de Posberry del período, que ya se importan para la cuenta
// corriente de clientes. Se separa lo vendido a clientes de lo vendido a los
// propios locales (clientes.es_sucursal): esto último se vuelve a vender en cada
// local, así que en el total de la empresa cuenta dos veces y se muestra aparte.

export interface FacturaVentaResumen {
  total: number
  es_nc: boolean
  anulada: boolean
  es_sucursal: boolean
}

export interface VentasMayorista {
  total: number
  aClientes: number
  aLocales: number
  /** Facturas (sin las notas de crédito). */
  facturas: number
}

const centavos = (n: number) => Math.round(n * 100) / 100

/** La NC resta; las anuladas no cuentan. Sin nada que sumar, null. */
export function sumarVentasMayorista(filas: FacturaVentaResumen[]): VentasMayorista | null {
  let aClientes = 0
  let aLocales = 0
  let facturas = 0
  let hay = false
  for (const f of filas) {
    if (f.anulada) continue
    hay = true
    const importe = (f.es_nc ? -1 : 1) * Number(f.total)
    if (f.es_sucursal) aLocales += importe; else aClientes += importe
    if (!f.es_nc) facturas++
  }
  if (!hay) return null
  aClientes = centavos(aClientes)
  aLocales = centavos(aLocales)
  return { total: centavos(aClientes + aLocales), aClientes, aLocales, facturas }
}
