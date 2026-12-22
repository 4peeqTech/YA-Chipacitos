// PROVISORIO (Santi, 22-12), hasta que se definan los roles: quién recibe los totales por mes
// del Resumen por local aunque la base no le deje leer Tesorería ni la cuenta corriente de
// clientes. El servidor los calcula y manda solo totales por local, sin facturas ni clientes.
// Es el único lugar donde se decide. El coordinador operativo tiene la pantalla pero no los
// recibe: ve «sin permiso» (y cuando se revisen los roles, no debería tener la pantalla).

const ROLES_CON_TOTALES = ['gerencia_directiva']

export function recibeTotalesDelResumen(acceso: { rol: string; permisos: string[]; quienMira?: unknown } | null): boolean {
  // Con «ver como», quien mira no gana nada que su propia cuenta no pueda leer.
  return !!acceso && !acceso.quienMira && acceso.permisos.includes('pantalla:resumen') && ROLES_CON_TOTALES.includes(acceso.rol)
}
