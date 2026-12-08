/**
 * Importes en es-AR: «1.500.000,00». Lo usa CampoImporte para mostrar el número
 * con miles mientras se escribe, sin que el cursor salte.
 *
 * Mientras se escribe, los puntos los pone la app: el que escribe solo tipea
 * dígitos y, para los centavos, una coma. Un punto tipeado al final, sin coma
 * todavía, se toma como la coma decimal (el teclado numérico manda punto).
 * Lo pegado de otro lado puede venir como «$ 1.500.000,50», «1,500,000.50» o
 * «1500000.50»: el último separador seguido de 1 o 2 dígitos es el decimal.
 *
 * Sin imports: lo corre `npm test` (node --test) sin compilar.
 */

function leerPegado(texto: string): number | null {
  const s = texto.replace(/[$\s]/g, '')
  if (!/^[\d.,]+$/.test(s)) return null
  const ult = Math.max(s.lastIndexOf('.'), s.lastIndexOf(','))
  const decimal = ult !== -1 && /^\d{1,2}$/.test(s.slice(ult + 1))
  const entero = (decimal ? s.slice(0, ult) : s).replace(/[.,]/g, '')
  const n = Number(decimal ? `${entero || '0'}.${s.slice(ult + 1)}` : entero)
  return Number.isFinite(n) ? n : null
}

const fmt = (decimales: number) =>
  new Intl.NumberFormat('es-AR', { minimumFractionDigits: decimales, maximumFractionDigits: decimales })

/** 1500000 → «1.500.000,00». */
export function formatearImporte(n: number, decimales = 2): string {
  return fmt(decimales).format(n)
}

/** Lo que muestra el campo (o lo que se pega) → número. Vacío o basura → null. */
export function leerImporte(texto: string): number | null {
  const s = (texto ?? '').trim()
  if (!s) return null
  // Formato propio del campo: puntos de miles y coma decimal.
  if (/^\d{1,3}(\.\d{3})*(,\d*)?$/.test(s) || /^\d+(,\d*)?$/.test(s)) {
    const n = Number(s.replace(/\./g, '').replace(',', '.').replace(/\.$/, ''))
    return Number.isFinite(n) ? n : null
  }
  return leerPegado(s)
}

/** Agrega los puntos de miles a una parte entera hecha solo de dígitos. */
function conMiles(entero: string): string {
  const limpio = entero.replace(/^0+(?=\d)/, '')
  return limpio.replace(/\B(?=(\d{3})+(?!\d))/g, '.')
}

/**
 * Normaliza lo tipeado: deja dígitos y una coma, con hasta `decimales` después,
 * y pone los puntos de miles. «1500000» → «1.500.000»; «1500,5» → «1.500,5»;
 * «1500.» → «1.500,».
 */
export function formatearTipeo(texto: string, decimales = 2): string {
  let s = (texto ?? '').replace(/[^\d.,]/g, '')
  if (!s.includes(',') && /\.$/.test(s) && decimales > 0) s = `${s.slice(0, -1)},`
  const coma = s.indexOf(',')
  const entero = (coma === -1 ? s : s.slice(0, coma)).replace(/\D/g, '')
  if (coma === -1 || decimales === 0) return conMiles(entero)
  const dec = s.slice(coma + 1).replace(/\D/g, '').slice(0, decimales)
  return `${conMiles(entero) || '0'},${dec}`
}

/** Cuántos dígitos y comas hay antes de `pos`: lo que el cursor tiene que conservar. */
export function significativosAntes(texto: string, pos: number): number {
  return texto.slice(0, pos).replace(/[^\d,]/g, '').length
}

/** La posición en `texto` que deja `n` dígitos y comas antes del cursor. */
export function posicionDeSignificativos(texto: string, n: number): number {
  if (n <= 0) return 0
  let vistos = 0
  for (let i = 0; i < texto.length; i++) {
    if (/[\d,]/.test(texto[i])) vistos++
    if (vistos === n) return i + 1
  }
  return texto.length
}
