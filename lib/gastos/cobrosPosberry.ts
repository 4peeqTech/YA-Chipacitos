// Ventas de los locales que venden con Posberry (Goya e Ituzaingó, 16-12): funciones
// puras. Cada venta de Posberry trae un solo medio de pago (scondpago) y su fecha en
// UTC; se suman por día de Argentina y medio, igual que los cobros de Fudo, y van a
// fudo_cobros_dia con caja_fudo = 'Posberry'. Tests: cobrosPosberry.test.mjs.
//
// La facturación sigue en Posberry (decisión de Santiago, 16-12): acá solo se lee.

import type { FilaCobroFudo } from './cobrosFudo'

/** Lo que hace falta de una venta de Posberry (la API LoopBack de Apps Externas). */
export interface VentaPosberryLocal {
  id: string
  fdocumento: string | null
  idtipodoc: string | null
  scondpago: string | null
  rtotbruto: number | null
  banulado: string | null
  deletedon: string | null
}

export const CAMPOS_VENTA_LOCAL = ['id', 'fdocumento', 'idtipodoc', 'scondpago', 'rtotbruto', 'banulado', 'deletedon'] as const

/** La «caja» con la que se guardan: separa estas filas de las de Fudo en las cuentas. */
export const CAJA_POSBERRY = 'Posberry'

/**
 * Nombre del medio. Solo se sabe que EFE es efectivo; los demás (T01, T02, T51, T52…)
 * van con su código hasta que se confirme qué son. Ojo: el nombre es la clave del
 * medio en Parámetros › Medios de pago; cambiarlo después pide pasar las filas viejas.
 */
const MEDIOS: Record<string, string> = { EFE: 'Efectivo' }

export function medioPosberry(codigo: string | null | undefined): string {
  const c = (codigo ?? '').trim().toUpperCase()
  if (!c) return 'Sin medio'
  return MEDIOS[c] ?? `Posberry ${c}`
}

const centavos = (n: number) => Math.round(n * 100) / 100

/** Día de Argentina (UTC−3) de un instante de Posberry, o null. */
export function diaArgentina(iso: string | null | undefined): string | null {
  const t = Date.parse(iso ?? '')
  return Number.isFinite(t) ? new Date(t - 3 * 3_600_000).toISOString().slice(0, 10) : null
}

/** Los instantes UTC que cubren de `desde` a `hasta` (días de Argentina, inclusive). */
export function limitesUtc(desde: string, hasta: string): { gte: string; lt: string } {
  const siguiente = new Date(Date.parse(`${hasta}T12:00:00Z`) + 86_400_000).toISOString().slice(0, 10)
  return { gte: `${desde}T03:00:00.000Z`, lt: `${siguiente}T03:00:00.000Z` }
}

/**
 * Las ventas sumadas por día y medio. Las anuladas y las borradas no cuentan; una
 * nota de crédito resta. Las «sin factura» (PSP) sí cuentan: son ventas del local.
 */
export function cobrosPosberryPorDia(ventas: VentaPosberryLocal[], desde: string, hasta: string): FilaCobroFudo[] {
  const suma = new Map<string, FilaCobroFudo>()
  for (const v of ventas) {
    if (v.banulado === 'T' || v.deletedon) continue
    const fecha = diaArgentina(v.fdocumento)
    if (!fecha || fecha < desde || fecha > hasta) continue
    const importe = Number(v.rtotbruto ?? 0)
    if (!Number.isFinite(importe) || importe === 0) continue
    const signo = (v.idtipodoc ?? '').toUpperCase().startsWith('NC') ? -1 : 1
    const medio = medioPosberry(v.scondpago)
    const clave = `${fecha}|${medio}`
    const f = suma.get(clave) ?? { fecha, caja_fudo: CAJA_POSBERRY, medio, importe: 0 }
    f.importe = centavos(f.importe + signo * Math.abs(importe))
    suma.set(clave, f)
  }
  return [...suma.values()].sort((a, b) => a.fecha.localeCompare(b.fecha) || a.medio.localeCompare(b.medio))
}
