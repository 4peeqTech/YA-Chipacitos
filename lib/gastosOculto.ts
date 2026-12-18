// Interruptor GASTOS_OCULTO (04-12): esconde el módulo Gastos para todos, Admin
// incluido, mientras se termina Gastos v2. La idea es que el resto de qa pueda
// salir a prod sin que nadie cargue gastos sobre un modelo que va a cambiar.
//
// Se prende con GASTOS_OCULTO=1 en las variables de Vercel del entorno (prod).
// next.config.ts la pasa al navegador, así el menú y el proxy deciden igual.
// Cambiarla pide un deploy nuevo.
//
// Lo de atrás sigue andando: las facturas de Compras crean su gasto y el cron
// de gastos corre (la sincronización con Fudo depende de GASTOS_FUDO_SYNC).
// Los permisos de las personas no se tocan: al apagarlo, cada uno vuelve a ver
// lo que tenía.

/** Pantallas (claves de MODULOS) que se esconden. Resumen por local no es de Gastos v2: queda. */
export const PANTALLAS_GASTOS: readonly string[] = ['gastos', 'gastos_pendientes', 'gastos_recurrentes', 'gastos_clasificar', 'gastos_meses', 'plan_cuentas', 'tesoreria_cuentas', 'tesoreria_cheques', 'tesoreria_cobros', 'tesoreria_clientes', 'tesoreria_proyeccion', 'tesoreria_liquidacion', 'gastos_iva', 'medios_fudo']

const RUTAS_GASTOS = ['/admin/gastos', '/admin/plan-cuentas', '/admin/tesoreria', '/admin/medios-fudo', '/api/gastos', '/api/tesoreria']

export function gastosOculto(): boolean {
  return process.env.GASTOS_OCULTO === '1'
}

export function rutaDeGastosOculta(pathname: string): boolean {
  return gastosOculto() && RUTAS_GASTOS.some(r => pathname === r || pathname.startsWith(r + '/'))
}

export function pantallaDeGastosOculta(moduloKey: string): boolean {
  return gastosOculto() && PANTALLAS_GASTOS.includes(moduloKey)
}
