// Gastos que se repiten (R4): se crean con fecha del día 1 y solo se elige qué día vencen.
// Lo mismo que hacen _gastos_vence_del_periodo y gastos_generar_recurrentes en la base.

function sumarMeses(periodo: string, n: number): string {
  const [a, m] = periodo.split('-').map(Number)
  return new Date(Date.UTC(a, m - 1 + n, 1)).toISOString().slice(0, 7)
}

/** Vencimiento (YYYY-MM-DD) del gasto de un mes (YYYY-MM). Un día 31 en un mes más corto vence el último día. */
export function venceDelPeriodo(periodo: string, dia: number, mesSiguiente: boolean): string {
  const mes = mesSiguiente ? sumarMeses(periodo, 1) : periodo
  const [a, m] = mes.split('-').map(Number)
  const ultimo = new Date(Date.UTC(a, m, 0)).getUTCDate()
  return `${mes}-${String(Math.min(dia, ultimo)).padStart(2, '0')}`
}

/** El primer mes que toma lo que dice el formulario: el de «Desde» si es nueva; al editar, nunca antes del que viene. */
export function mesDelPrimerGasto(desde: string, hoy: string, esNueva: boolean): string {
  const mes = desde.slice(0, 7)
  if (esNueva) return mes
  const siguiente = sumarMeses(hoy.slice(0, 7), 1)
  return mes > siguiente ? mes : siguiente
}

/** "vence el 5", "vence el último día del mes siguiente". */
export function textoVence(dia: number | null, mesSiguiente: boolean | null): string {
  if (!dia) return '—'
  if (dia >= 31) return `vence el último día del mes${mesSiguiente ? ' siguiente' : ''}`
  return `vence el ${dia}${mesSiguiente ? ' del mes siguiente' : ''}`
}
