/**
 * Carga del gasto (Gastos y pagos G3): comprobante, desglose de IVA, período,
 * reparto entre unidades y vencimientos. Las mismas reglas que valida
 * gastos_guardar en la base; acá sirven para avisar antes de guardar y para
 * proponer valores. Sin imports: lo corre `npm test` (node --test) sin compilar.
 */

export type TipoComprobante = 'A' | 'B' | 'C' | 'NC' | 'ticket' | 'sin_factura'

export const TIPOS_COMPROBANTE: { valor: TipoComprobante; label: string }[] = [
  { valor: 'A', label: 'Factura A' },
  { valor: 'B', label: 'Factura B' },
  { valor: 'C', label: 'Factura C' },
  { valor: 'NC', label: 'Nota de crédito' },
  { valor: 'ticket', label: 'Ticket' },
  { valor: 'sin_factura', label: 'Sin factura' },
]

export function esTipoComprobante(v: unknown): v is TipoComprobante {
  return TIPOS_COMPROBANTE.some(t => t.valor === v)
}

/** Factura y nota de crédito llevan número. */
export const conNumero = (t: TipoComprobante | '') => t === 'A' || t === 'B' || t === 'C' || t === 'NC'
/** Factura A y nota de crédito llevan neto, IVA e impuestos. */
export const conDesglose = (t: TipoComprobante | '') => t === 'A' || t === 'NC'

const r2 = (n: number) => Math.round(n * 100) / 100

export interface Desglose {
  neto: number | null
  iva21: number | null
  iva105: number | null
  iva27: number | null
  percepIva: number | null
  percepIibb: number | null
  otros: number | null
}

export const DESGLOSE_VACIO: Desglose = { neto: null, iva21: null, iva105: null, iva27: null, percepIva: null, percepIibb: null, otros: null }

/**
 * 21-12: un comprobante solo para el crédito fiscal (cuenta 1.4.01.03) suma únicamente su IVA,
 * así que tiene que ser una Factura A (o su nota de crédito) con el neto y el IVA cargados.
 * Lo usan el formulario y la acción del servidor.
 */
export function faltaParaCreditoFiscal(
  tipo: TipoComprobante | '' | null,
  d: Pick<Desglose, 'neto' | 'iva21' | 'iva105' | 'iva27'>,
): { campo: 'comprobante' | 'desglose'; mensaje: string } | null {
  if (!conDesglose(tipo ?? '')) {
    return { campo: 'comprobante', mensaje: 'Un comprobante solo para el crédito fiscal es una Factura A (o su nota de crédito).' }
  }
  const iva = (d.iva21 ?? 0) + (d.iva105 ?? 0) + (d.iva27 ?? 0)
  if (d.neto == null || d.neto <= 0 || iva <= 0) {
    return { campo: 'desglose', mensaje: 'Cargá el neto y el IVA en «Neto, IVA e impuestos»: es lo único que suma en la posición de IVA.' }
  }
  return null
}

export function sumaDesglose(d: Desglose): number {
  return r2([d.neto, d.iva21, d.iva105, d.iva27, d.percepIva, d.percepIibb, d.otros].reduce<number>((s, x) => s + (x ?? 0), 0))
}

/** El IVA de una alícuota sobre el neto (21 → 21 %). */
export function ivaDe(neto: number, alicuota: number): number {
  return r2(neto * alicuota / 100)
}

/** «1-123», «0001 00000123», «000100000123» → «0001-00000123»; un número corto (ticket) queda en dígitos. */
export function normalizarComprobante(s: string): string | null {
  const v = (s ?? '').trim()
  if (!v) return null
  const m = v.match(/^\D*(\d{1,5})\D+(\d{1,8})\D*$/)
  if (m) return `${m[1].padStart(4, '0')}-${m[2].padStart(8, '0')}`
  const d = v.replace(/\D/g, '')
  if (d.length >= 9 && d.length <= 13) return `${d.slice(0, -8).padStart(4, '0')}-${d.slice(-8)}`
  return d || null
}

/** El período de imputación por defecto: el mes de la fecha (AAAA-MM). */
export function periodoDe(fecha: string): string {
  return /^\d{4}-\d{2}/.test(fecha) ? fecha.slice(0, 7) : ''
}

export function sumarDias(fecha: string, dias: number): string {
  const d = new Date(`${fecha}T12:00:00Z`)
  d.setUTCDate(d.getUTCDate() + dias)
  return d.toISOString().slice(0, 10)
}

/** Parte un monto en n partes; los centavos que sobran van a la última. */
export function partir(monto: number, n: number): number[] {
  if (n <= 0) return []
  const parte = r2(monto / n)
  return Array.from({ length: n }, (_, i) => (i === n - 1 ? r2(monto - parte * (n - 1)) : parte))
}

export interface Vencimiento { fecha: string; importe: number | null }

/** Lo que propone el plazo del proveedor: en cuotas, a N días, o el vencimiento que ya había. */
export function vencimientosPorPlazo(
  fecha: string, monto: number | null, plazoDias: number | null, plazosCuotas: number[] | null, fechaVencimiento = '',
): Vencimiento[] {
  if (!fecha) return [{ fecha: fechaVencimiento, importe: monto }]
  if (plazosCuotas && plazosCuotas.length > 0) {
    const partes = monto != null && monto > 0 ? partir(monto, plazosCuotas.length) : plazosCuotas.map(() => null)
    return plazosCuotas.map((dias, i) => ({ fecha: sumarDias(fecha, dias), importe: partes[i] }))
  }
  if (!fechaVencimiento && plazoDias != null) return [{ fecha: sumarDias(fecha, plazoDias), importe: monto }]
  return [{ fecha: fechaVencimiento, importe: monto }]
}

/**
 * Los vencimientos que propone el formulario según el comprobante: una nota de crédito
 * no se paga en cuotas (un solo vencimiento, el día de su fecha, por el total), aunque el
 * proveedor tenga plazos. La base guarda lo mismo (_gastos_nc_un_vencimiento).
 */
export function vencimientosSegunComprobante(
  tipo: string, fecha: string, monto: number | null, plazoDias: number | null, plazosCuotas: number[] | null,
): Vencimiento[] {
  if (tipo === 'NC') return [{ fecha, importe: monto }]
  return vencimientosPorPlazo(fecha, monto, plazoDias, plazosCuotas)
}

/** Si cambia el monto: un solo vencimiento lo sigue; varios se vuelven a partir en las mismas fechas. */
export function ajustarAlMonto(v: Vencimiento[], monto: number | null): Vencimiento[] {
  if (v.length <= 1) return [{ fecha: v[0]?.fecha ?? '', importe: monto }]
  if (monto == null || monto <= 0) return v.map(x => ({ ...x, importe: null }))
  const partes = partir(monto, v.length)
  return v.map((x, i) => ({ ...x, importe: partes[i] }))
}

/** «Completar»: lo que le falta a la cuota i para que todas sumen el monto. Null si no falta nada. */
export function faltaParaCuota(v: Vencimiento[], i: number, monto: number | null): number | null {
  if (monto == null) return null
  const falta = r2(monto - v.reduce((s, x, j) => (j === i ? s : s + (x.importe ?? 0)), 0))
  return falta > 0 ? falta : null
}

export const importeDePorcentaje = (monto: number, porcentaje: number) => r2(monto * porcentaje / 100)
export const porcentajeDeImporte = (monto: number, importe: number) => (monto > 0 ? r2(importe / monto * 100) : null)

export const MAX_VENCIMIENTOS = 24

/** Cuotas iguales cada tantos días desde la primera. Null si falta un dato o una cuota quedaría en cero. */
export function cuotasIguales(monto: number | null, n: number | null, primera: string, cadaDias: number | null): Vencimiento[] | null {
  if (monto == null || !primera || !n || n < 2 || n > MAX_VENCIMIENTOS || !cadaDias || cadaDias < 1) return null
  const partes = partir(monto, n)
  if (partes.some(p => p <= 0)) return null
  return partes.map((importe, i) => ({ fecha: sumarDias(primera, cadaDias * i), importe }))
}

const pesos = (n: number) => `$ ${n.toLocaleString('es-AR', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`

export function validarVencimientos(v: Vencimiento[], monto: number | null): string | null {
  if (v.length === 0) return 'Falta el vencimiento.'
  if (v.length > MAX_VENCIMIENTOS) return `Hasta ${MAX_VENCIMIENTOS} vencimientos por gasto.`
  if (v.some(x => x.importe == null || x.importe <= 0)) return 'Cada vencimiento tiene que tener un importe.'
  if (v.length > 1 && v.some(x => !x.fecha)) return 'Con más de un vencimiento, cada uno lleva su fecha.'
  const suma = r2(v.reduce((s, x) => s + (x.importe ?? 0), 0))
  if (monto != null && suma !== r2(monto)) return `Los vencimientos suman ${pesos(suma)} y el gasto es de ${pesos(r2(monto))}.`
  return null
}

export type ModoReparto = 'porcentaje' | 'importe'
export interface LineaReparto { unidad: string; valor: number | null }

export function sumaReparto(lineas: LineaReparto[]): number {
  return r2(lineas.reduce((s, l) => s + (l.valor ?? 0), 0))
}

export function validarReparto(lineas: LineaReparto[], modo: ModoReparto, monto: number | null): string | null {
  if (lineas.length === 0) return null
  if (lineas.some(l => !l.unidad)) return 'Elegí la unidad de cada línea del reparto.'
  if (new Set(lineas.map(l => l.unidad)).size !== lineas.length) return 'Una unidad aparece dos veces en el reparto.'
  if (lineas.some(l => l.valor == null || l.valor <= 0)) return 'Cada unidad del reparto lleva su parte.'
  const suma = sumaReparto(lineas)
  if (modo === 'porcentaje' && Math.abs(suma - 100) > 0.001) return `El reparto suma ${suma} %: tiene que dar 100 %.`
  if (modo === 'importe' && monto != null && suma !== r2(monto)) return `El reparto suma ${suma.toFixed(2)} y el gasto es de ${r2(monto).toFixed(2)}.`
  return null
}

/** Para la RPC: [] si no se reparte (todo va al local). */
export function repartoParaGuardar(repartir: boolean, lineas: LineaReparto[], modo: ModoReparto):
  { unidad: string; porcentaje: number | null; importe: number | null }[] {
  if (!repartir) return []
  return lineas.map(l => ({
    unidad: l.unidad,
    porcentaje: modo === 'porcentaje' ? l.valor : null,
    importe: modo === 'importe' ? l.valor : null,
  }))
}
