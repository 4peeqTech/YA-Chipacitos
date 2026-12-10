// Cobros de Fudo (G7): funciones puras. Lo que se lee de /payments se agrega
// por día de Argentina y medio, igual que la pestaña Caja de Ventas Fudo; la
// base (fudo_cobros_aplicar) reescribe el rango del local. Fudo no trae la caja
// en /payments: caja_fudo queda vacía. Tests: cobrosFudo.test.mjs.

/** Lo que hace falta de un pago de Fudo (MovimientoFudo de lib/fudoVentas). */
export interface PagoFudo {
  fecha: string
  medio: string
  monto: number
  origen: 'venta' | 'gasto' | 'otro'
  cancelado: boolean
}

export interface FilaCobroFudo {
  fecha: string
  caja_fudo: string
  medio: string
  importe: number
}

const DIA_MS = 86_400_000
const centavos = (n: number) => Math.round(n * 100) / 100

/** Día de Argentina (UTC−3) de un instante de Fudo, o null. */
function diaArgentina(iso: string): string | null {
  const t = Date.parse(iso)
  return Number.isFinite(t) ? new Date(t - 3 * 3_600_000).toISOString().slice(0, 10) : null
}

/** Solo los cobros de ventas, sin anulados, sumados por día y medio. */
export function cobrosPorDia(pagos: PagoFudo[]): FilaCobroFudo[] {
  const suma = new Map<string, FilaCobroFudo>()
  for (const p of pagos) {
    if (p.cancelado || p.origen !== 'venta') continue
    const fecha = diaArgentina(p.fecha)
    if (!fecha) continue
    const clave = `${fecha}|${p.medio}`
    const f = suma.get(clave) ?? { fecha, caja_fudo: '', medio: p.medio, importe: 0 }
    f.importe = centavos(f.importe + p.monto)
    suma.set(clave, f)
  }
  return [...suma.values()].sort((a, b) => a.fecha.localeCompare(b.fecha) || a.medio.localeCompare(b.medio))
}

const sumarDias = (dia: string, n: number) => new Date(Date.parse(`${dia}T12:00:00Z`) + n * DIA_MS).toISOString().slice(0, 10)

/**
 * Qué días importar: los últimos `dias` (hoy incluido) o, si la última
 * importación buena terminó antes, desde el día siguiente. Nunca más de 62 días.
 */
export function rangoImportacion(hoy: string, ultimoHastaOk: string | null, dias = 7): { desde: string; hasta: string } {
  let desde = sumarDias(hoy, -(dias - 1))
  if (ultimoHastaOk) {
    const siguiente = sumarDias(ultimoHastaOk, 1)
    if (siguiente < desde) desde = siguiente
  }
  const tope = sumarDias(hoy, -61)
  return { desde: desde < tope ? tope : desde, hasta: hoy }
}
