// De quién es cada compra interna que un local cargó en Fudo (T12, 22-12). Posberry solo
// tiene lo que factura la fábrica, así que para comparar (o reemplazar) hay que separar lo
// de la churrería y lo de otros locales.
//
// «Sucursal Ya! Chipacitos» se usa para las dos cosas: compras a la fábrica (Posberry tiene
// una factura a ese local, el mismo día y por el mismo total, centavos más o menos) y gastos entre locales (un
// envío, un arreglo), que no están en Posberry.

export type OrigenCompra = 'fabrica' | 'churreria' | 'otro_local'

export interface CompraInterna {
  id: string
  local: string | null
  fecha: string
  monto: number
  proveedor: string | null
}

const normal = (s: string | null) =>
  (s ?? '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, ' ').trim()

/** Los locales suelen redondear los centavos del total de Posberry (hasta $ 0,55 visto en QA). */
const TOLERANCIA = 1

export function origenDeCompras(
  compras: CompraInterna[],
  facturas: { local: string | null; fecha: string; total: number; es_nc: boolean }[],
): Record<string, OrigenCompra> {
  // Cada factura respalda una sola compra.
  const libres = facturas.filter(f => !f.es_nc)
  const r: Record<string, OrigenCompra> = {}
  for (const c of compras) {
    const p = normal(c.proveedor)
    if (p === 'churros tubo') { r[c.id] = 'churreria'; continue }
    if (!p.startsWith('sucursal ya')) { r[c.id] = 'fabrica'; continue }
    const i = libres.findIndex(f => f.local === c.local && f.fecha === c.fecha && Math.abs(f.total - c.monto) < TOLERANCIA)
    if (i >= 0) libres.splice(i, 1)
    r[c.id] = i >= 0 ? 'fabrica' : 'otro_local'
  }
  return r
}
