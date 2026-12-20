// Facturas electrónicas de las ventas de los locales con Fudo (20-12) → fudo_comprobantes.
// Funciones puras: de un CommercialDocument de Fudo (/commercial-documents) a la fila que
// guarda la base. El IVA sale de lo que informó Fudo a AFIP, no de dividir por 1,21.

/** Tipo AFIP (printData.typeCode) → el código que usa la posición de IVA (FCB, NCB…). */
const POR_CODIGO_AFIP: Record<number, string> = {
  1: 'FCA', 2: 'NDA', 3: 'NCA',
  6: 'FCB', 7: 'NDB', 8: 'NCB',
  11: 'FCC', 12: 'NDC', 13: 'NCC',
  51: 'FCM', 52: 'NDM', 53: 'NCM',
}

/** printData.billType («factura_b», «nota_de_credito_a»…) por si no viene el código. */
function porBillType(v: unknown): string | null {
  const m = /^(factura|nota_de_credito|nota_de_debito)_([abcm])$/i.exec(String(v ?? '').trim())
  if (!m) return null
  const pref = { factura: 'FC', nota_de_credito: 'NC', nota_de_debito: 'ND' }[m[1].toLowerCase() as 'factura']
  return pref + m[2].toUpperCase()
}

export interface ComprobanteFudo {
  fudo_id: string
  fecha: string
  tipo: string
  punto_venta: number | null
  numero: string | null
  neto: number
  iva: number
  total: number
  cae: string | null
}

const num = (v: unknown) => {
  const n = Number(v)
  return Number.isFinite(n) ? Math.round(n * 100) / 100 : 0
}

/** La fecha de un instante en Argentina (UTC−3, sin horario de verano). */
function diaArgentina(iso: string): string {
  return new Date(Date.parse(iso) - 3 * 3_600_000).toISOString().slice(0, 10)
}

type Doc = { id?: string | number; attributes?: Record<string, unknown> }

/** Una factura de Fudo, o null si no se emitió (o AFIP no la aceptó) o no se reconoce el tipo. */
export function comprobanteDeFudo(doc: Doc): ComprobanteFudo | null {
  const a = doc.attributes ?? {}
  if (a.isEmitted !== true || String(a.status ?? '').toUpperCase() !== 'ACCEPTED') return null
  const pd = (a.printData && typeof a.printData === 'object' ? a.printData : {}) as Record<string, unknown>
  const tipo = POR_CODIGO_AFIP[Number(pd.typeCode)] ?? porBillType(pd.billType)
  if (!tipo || doc.id == null) return null
  const fecha = typeof pd.date === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(pd.date) ? pd.date
    : typeof a.emissionDate === 'string' && a.emissionDate ? diaArgentina(a.emissionDate)
    : typeof a.createdAt === 'string' ? diaArgentina(a.createdAt) : null
  if (!fecha) return null
  const pv = Number(pd.pointOfSale)
  const nro = pd.number ?? a.number
  return {
    fudo_id: String(doc.id),
    fecha,
    tipo,
    punto_venta: Number.isFinite(pv) && pv > 0 ? pv : null,
    numero: nro == null || nro === '' ? null
      : Number.isFinite(pv) && pv > 0 ? `${String(pv).padStart(4, '0')}-${String(nro).padStart(8, '0')}` : String(nro),
    neto: num(pd.netTotal ?? a.subtotal),
    iva: num(pd.ivaAmount ?? a.taxAmount),
    total: num(pd.total ?? a.grandTotal),
    cae: pd.cae == null || pd.cae === '' ? null : String(pd.cae),
  }
}
