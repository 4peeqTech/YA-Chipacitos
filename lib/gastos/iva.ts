// Gastos › Posición de IVA (reunión del 09-12): por razón social y mes, el IVA de
// las compras (crédito) contra el de las ventas del mayorista que llegan de
// Posberry (débito). Es una guía para la gestión, no la liquidación del contador:
// las ventas de los locales por Fudo no traen el IVA discriminado y no entran.
// La base trae los comprobantes (gastos_posicion_iva); acá se suman. iva.test.mjs.

export interface FilaIva {
  lado: 'credito' | 'debito'
  razonSocialId: string | null
  razonSocial: string | null
  condicionIva: string | null
  documentoId: string
  fecha: string
  /** Compras: 'A' o 'NC'. Ventas: el tipo de Posberry (FCA, FCB, NCA, PSP…). */
  tipo: string
  numero: string | null
  contraparte: string
  unidad: string | null
  /** null en una compra cargada sin desglose. */
  neto: number | null
  iva: number
  percepcion: number
  total: number
  /** 20-12: cuántos comprobantes hay en la fila (las ventas de Fudo agrupan un día). Por defecto, 1. */
  cantidad?: number
}

export interface ComprobanteIva {
  id: string
  fecha: string
  tipo: string
  numero: string | null
  contraparte: string
  unidad: string | null
  /** Con signo: una NC resta. */
  neto: number
  iva: number
  percepcion: number
  total: number
  /** Cuántos comprobantes representa (una fila de Fudo es un día entero). 20-12. */
  cantidad: number
}

/** Cuántos comprobantes hay en una lista (las filas de Fudo agrupan muchos). */
export function contarComprobantes(lista: Pick<ComprobanteIva, 'cantidad'>[]): number {
  return lista.reduce((n, c) => n + c.cantidad, 0)
}

export interface PosicionRazon {
  /** null: unidades sin razón social asignada. */
  id: string | null
  nombre: string
  condicionIva: string | null
  credito: { iva: number; percepciones: number; total: number; comprobantes: ComprobanteIva[] }
  debito: { iva: number; comprobantes: ComprobanteIva[] }
  /** Débito − crédito. Positivo: a pagar; negativo: a favor. */
  diferencia: number
  /** Facturas A o NC de compras sin desglose: no suman al crédito. */
  sinDesglose: ComprobanteIva[]
  /** Ventas «sin factura» de Posberry (PSP, NCP): no llevan IVA. */
  sinFactura: { cantidad: number; total: number }
  /** 20-12: facturas C (de un local monotributista, en Fudo): no llevan IVA. */
  facturasC: { cantidad: number; total: number }
}

const centavos = (n: number) => Math.round(n * 100) / 100

/** Comprobantes de venta que llevan IVA: factura, nota de crédito o de débito A, B o M. */
export function ventaConIva(tipo: string): boolean {
  return /^(FC|NC|ND)[ABM]$/.test(tipo)
}

/** Compras: la NC (tipo 'NC'). Ventas: lo que empieza con NC. */
function esNc(f: Pick<FilaIva, 'lado' | 'tipo'>): boolean {
  return f.lado === 'credito' ? f.tipo === 'NC' : f.tipo.startsWith('NC')
}

function comprobante(f: FilaIva): ComprobanteIva {
  const s = esNc(f) ? -1 : 1
  return {
    id: f.documentoId, fecha: f.fecha, tipo: f.tipo, numero: f.numero, contraparte: f.contraparte, unidad: f.unidad,
    neto: centavos(s * Math.abs(f.neto ?? 0)), iva: centavos(s * Math.abs(f.iva)),
    percepcion: centavos(s * Math.abs(f.percepcion)), total: centavos(s * Math.abs(f.total)),
    cantidad: f.cantidad ?? 1,
  }
}

export function posicionIva(filas: FilaIva[]): PosicionRazon[] {
  const porRazon = new Map<string, PosicionRazon>()
  const razon = (f: FilaIva): PosicionRazon => {
    const clave = f.razonSocialId ?? ''
    let r = porRazon.get(clave)
    if (!r) {
      r = {
        id: f.razonSocialId, nombre: f.razonSocial ?? 'Sin razón social asignada', condicionIva: f.condicionIva,
        credito: { iva: 0, percepciones: 0, total: 0, comprobantes: [] },
        debito: { iva: 0, comprobantes: [] },
        diferencia: 0, sinDesglose: [], sinFactura: { cantidad: 0, total: 0 }, facturasC: { cantidad: 0, total: 0 },
      }
      porRazon.set(clave, r)
    }
    return r
  }

  for (const f of filas) {
    const r = razon(f)
    const c = comprobante(f)
    if (f.lado === 'credito') {
      if (f.neto == null) { r.sinDesglose.push(c); continue }
      r.credito.comprobantes.push(c)
      r.credito.iva += c.iva
      r.credito.percepciones += c.percepcion
    } else if (ventaConIva(f.tipo)) {
      r.debito.comprobantes.push(c)
      r.debito.iva += c.iva
    } else if (/^(FC|NC|ND)C$/.test(f.tipo)) {
      r.facturasC.cantidad += f.cantidad ?? 1
      r.facturasC.total += c.total
    } else {
      r.sinFactura.cantidad += f.cantidad ?? 1
      r.sinFactura.total += c.total
    }
  }

  const orden = (a: ComprobanteIva, b: ComprobanteIva) => a.fecha.localeCompare(b.fecha) || (a.numero ?? '').localeCompare(b.numero ?? '')
  return [...porRazon.values()]
    .map(r => {
      const iva = centavos(r.credito.iva)
      const percepciones = centavos(r.credito.percepciones)
      const total = centavos(iva + percepciones)
      const debito = centavos(r.debito.iva)
      return {
        ...r,
        credito: { iva, percepciones, total, comprobantes: r.credito.comprobantes.sort(orden) },
        debito: { iva: debito, comprobantes: r.debito.comprobantes.sort(orden) },
        diferencia: centavos(debito - total),
        sinDesglose: r.sinDesglose.sort(orden),
        sinFactura: { cantidad: r.sinFactura.cantidad, total: centavos(r.sinFactura.total) },
        facturasC: { cantidad: r.facturasC.cantidad, total: centavos(r.facturasC.total) },
      }
    })
    // Primero las que tienen razón social, por nombre; al final las unidades sin asignar.
    .sort((a, b) => Number(a.id == null) - Number(b.id == null) || a.nombre.localeCompare(b.nombre))
}
