/**
 * CUIT: la misma regla que _cuit_valido en la base (11 dígitos y dígito
 * verificador, módulo 11 con pesos 5432765432). Sin imports: lo corre npm test.
 */

export function soloDigitos(cuit: string | null | undefined): string {
  return (cuit ?? '').replace(/\D/g, '')
}

export function cuitValido(cuit: string | null | undefined): boolean {
  const c = soloDigitos(cuit)
  if (c.length !== 11) return false
  const pesos = [5, 4, 3, 2, 7, 6, 5, 4, 3, 2]
  const suma = pesos.reduce((s, p, i) => s + p * Number(c[i]), 0)
  let dv = 11 - (suma % 11)
  if (dv === 11) dv = 0
  return dv !== 10 && dv === Number(c[10])
}

/** «20999999906» → «20-99999990-6». Si no tiene 11 dígitos, lo devuelve como vino. */
export function formatearCuit(cuit: string): string {
  const c = soloDigitos(cuit)
  return c.length === 11 ? `${c.slice(0, 2)}-${c.slice(2, 10)}-${c.slice(10)}` : cuit.trim()
}
