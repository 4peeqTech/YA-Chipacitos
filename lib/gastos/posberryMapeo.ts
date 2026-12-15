// Traduce clientes y ventas de Posberry a lo que reciben las RPC
// posberry_clientes_aplicar y posberry_ventas_aplicar (20261214100000).

export interface ClientePosberry {
  id: string
  scodcliente?: string | null
  srazonsocial?: string | null
  snombrefantasia?: string | null
  scuit?: string | null
  scondicioniva?: string | null
  bcredito?: string | null
  rlimitecredito?: number | null
  bactivo?: string | null
  updatedon?: string | null
  deletedon?: string | null
}

export interface VentaPosberry {
  id: string
  idcliente: string | null
  idtipodoc: string | null
  idpv?: number | null
  idnumdoc?: number | null
  cae?: string | null
  fdocumento: string | null
  rtotneto?: number | null
  rtotimpuestos?: number | null
  rtotbruto?: number | null
  rtotsaldo?: number | null
  scondventa?: string | null
  banulado?: string | null
  fanulacion?: string | null
  idnctipodoc?: string | null
  idncnumdoc?: number | null
  updatedon?: string | null
  deletedon?: string | null
}

export const CAMPOS_CLIENTE = ['id', 'scodcliente', 'srazonsocial', 'snombrefantasia', 'scuit', 'scondicioniva',
  'bcredito', 'rlimitecredito', 'bactivo', 'updatedon', 'deletedon'] as const

export const CAMPOS_VENTA = ['id', 'idcliente', 'idtipodoc', 'idpv', 'idnumdoc', 'cae', 'fdocumento', 'rtotneto',
  'rtotimpuestos', 'rtotbruto', 'rtotsaldo', 'scondventa', 'banulado', 'fanulacion', 'idnctipodoc', 'idncnumdoc',
  'updatedon', 'deletedon'] as const

const texto = (v: string | null | undefined) => (v ?? '').replace(/\s+/g, ' ').trim()

export function clienteParaAplicar(c: ClientePosberry) {
  return {
    posberry_id: c.id,
    codigo: texto(c.scodcliente) || null,
    razon_social: texto(c.srazonsocial),
    nombre_fantasia: texto(c.snombrefantasia),
    cuit: texto(c.scuit) || null,
    condicion_iva: texto(c.scondicioniva) || null,
    credito: c.bcredito === 'T',
    limite_credito: c.rlimitecredito != null && c.rlimitecredito > 0 ? c.rlimitecredito : null,
    activo: c.bactivo !== 'F' && !c.deletedon,
    actualizado: c.updatedon ?? null,
  }
}

/** null si la venta no sirve para la cuenta corriente (sin cliente, sin tipo o sin ninguna fecha). */
export function ventaParaAplicar(v: VentaPosberry) {
  const tipo = texto(v.idtipodoc).toUpperCase()
  // Sin fecha del comprobante (un borrador roto) se usa la de modificación: una fila así no frena la importación.
  const fecha = v.fdocumento ?? v.updatedon ?? null
  if (!v.idcliente || !/^[A-Z]{2,4}$/.test(tipo) || !fecha) return null
  const anulada = v.banulado === 'T' || Boolean(v.deletedon)
  return {
    posberry_id: v.id,
    cliente_posberry_id: v.idcliente,
    tipo,
    punto_venta: v.idpv ?? null,
    numero: v.idnumdoc ?? null,
    cae: texto(v.cae) || null,
    fecha_hora: fecha,
    neto: v.rtotneto ?? null,
    impuestos: v.rtotimpuestos ?? null,
    total: Math.abs(v.rtotbruto ?? 0),
    contado: texto(v.scondventa).toUpperCase() === 'CDO',
    anulada,
    anulada_en: anulada ? (v.fanulacion ?? v.deletedon ?? null) : null,
    nc_ref_tipo: tipo.startsWith('NC') ? texto(v.idnctipodoc).toUpperCase() || null : null,
    nc_ref_numero: tipo.startsWith('NC') ? v.idncnumdoc ?? null : null,
    saldo_posberry: v.rtotsaldo ?? null,
    actualizado: v.updatedon ?? null,
  }
}

/** El updatedon más nuevo de una tanda (para la próxima importación). */
export function masNuevo(actual: string | null, filas: { updatedon?: string | null }[]): string | null {
  let max = actual
  for (const f of filas) if (f.updatedon && (!max || f.updatedon > max)) max = f.updatedon
  return max
}

/**
 * Lo que cambió desde la última importación, desde esa fecha inclusive. Posberry
 * guarda la fecha con más precisión que la que devuelve: con «gt» o con igualdad
 * se pierden o se repiten filas del borde; con «gte» solo se repiten (y la
 * importación no duplica).
 */
export function filtroIncremental(desde: string) {
  return { updatedon: { gte: desde } }
}
