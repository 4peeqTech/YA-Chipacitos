// Texto del historial de permisos (permisos_historial), compartido por la ficha
// de cada persona (Usuarios) y el editor de Roles.

import { AREAS } from './catalogo'
import { nombrePermiso } from './editor'

// En hora de Argentina, no la del que renderiza: la ficha también se arma en el
// servidor (UTC) y una hora distinta rompía la hidratación.
const FECHA_HORA = new Intl.DateTimeFormat('es-AR', {
  timeZone: 'America/Argentina/Buenos_Aires', day: '2-digit', month: '2-digit', year: 'numeric', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
})

export function fechaHora(iso: string) {
  const p = Object.fromEntries(FECHA_HORA.formatToParts(new Date(iso)).map(x => [x.type, x.value]))
  return `${p.day}-${p.month}-${p.year} · ${p.hour}:${p.minute}`
}

export const listaDe = (v: unknown) => (Array.isArray(v) ? v.map(String) : [])

const nombreArea = (a: string) => AREAS.find(x => x.clave === a)?.nombre ?? a

/** La fila del rol que escribe roles_guardar: áreas y permisos que sumó o sacó, y a cuántos afectó. */
export function textoCambioDeRol(c: Record<string, unknown>): string {
  const partes: string[] = []
  if (listaDe(c.areas_gana).length) partes.push(`Áreas: suma ${listaDe(c.areas_gana).map(nombreArea).join(', ')}.`)
  if (listaDe(c.areas_pierde).length) partes.push(`Áreas: saca ${listaDe(c.areas_pierde).map(nombreArea).join(', ')}.`)
  if (listaDe(c.agrega).length) partes.push(`Pantallas y acciones: suma ${listaDe(c.agrega).map(nombrePermiso).join(', ')}.`)
  if (listaDe(c.quita).length) partes.push(`Pantallas y acciones: saca ${listaDe(c.quita).map(nombrePermiso).join(', ')}.`)
  if (partes.length === 0) partes.push('Guardado sin cambios.')
  const n = Number(c.afectadas ?? 0)
  partes.push(n ? `Cambió el acceso de ${n} persona${n === 1 ? '' : 's'}.` : 'No cambió el acceso de nadie.')
  return partes.join(' ')
}
