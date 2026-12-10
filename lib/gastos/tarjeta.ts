// Tarjeta de crédito (G8). Espeja cómo pagos_registrar arma las cuotas para
// mostrarlas antes de guardar; la base decide. Si cambia una, cambia la otra
// (y tarjeta.test.mjs).

export interface CuotaTarjeta {
  nro: number
  /** Primer día del mes (AAAA-MM-01). */
  mes: string
  importe: number
}

const centavos = (n: number) => Math.round(n * 100) / 100

/**
 * Las cuotas de una compra: desde el mes siguiente, o desde el mismo si la
 * compra es antes del día de cierre de la tarjeta. El redondeo va en la última.
 */
export function cuotasDeCompra(importe: number, cuotas: number, fecha: string, diaCierre: number | null): CuotaTarjeta[] {
  if (!(importe > 0) || !Number.isInteger(cuotas) || cuotas < 1 || cuotas > 24 || !/^\d{4}-\d{2}-\d{2}$/.test(fecha)) return []
  const [a, m, d] = fecha.split('-').map(Number)
  const desde = diaCierre != null && d < diaCierre ? 0 : 1
  const cuota = centavos(importe / cuotas)
  return Array.from({ length: cuotas }, (_, i) => {
    const t = new Date(Date.UTC(a, m - 1 + desde + i, 1))
    return {
      nro: i + 1,
      mes: t.toISOString().slice(0, 10),
      importe: i === cuotas - 1 ? centavos(importe - cuota * (cuotas - 1)) : cuota,
    }
  })
}

const MESES = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic']

/** «ene 2027» para un AAAA-MM-01. */
export function nombreMesCorto(mes: string): string {
  return `${MESES[Number(mes.slice(5, 7)) - 1]} ${mes.slice(0, 4)}`
}
