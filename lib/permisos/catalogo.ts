// Catálogo de permisos (épica roles y permisos, T1). Es la fuente de verdad:
// la migración 20261119120000 lo siembra en permisos_catalogo con las mismas
// claves, y _check_resolver.ts compara que no se desfasen.
//
// - Área: a qué parte de la app entra (la da el rol, nunca la persona).
// - Pantalla: un módulo de Administración (MODULOS) o Tareas, que es transversal.
// - Acción: algo puntual que no alcanza con tener la pantalla.

import { MODULOS } from '@/lib/modulos'

export type Area = 'administracion' | 'locales' | 'fabrica' | 'deposito' | 'mayorista'

export const AREAS: { clave: Area; nombre: string; ruta: string }[] = [
  { clave: 'administracion', nombre: 'Administración', ruta: '/admin' },
  { clave: 'locales',        nombre: 'Locales',        ruta: '/local' },
  { clave: 'fabrica',        nombre: 'Fábrica',        ruta: '/fabrica' },
  { clave: 'deposito',       nombre: 'Depósito',       ruta: '/deposito' },
  { clave: 'mayorista',      nombre: 'Mayorista',      ruta: '/mayorista' },
]

export function esArea(v: unknown): v is Area {
  return AREAS.some(a => a.clave === v)
}

export type TipoPermiso = 'pantalla' | 'accion'

export interface PermisoCatalogo {
  clave: string
  tipo: TipoPermiso
  /** null = transversal (Tareas, y acciones que no son de un área). */
  area: Area | null
  nombre: string
  ayuda?: string
  /** Sección del menú (pantallas de Administración), para agrupar en el editor. */
  seccion?: string
  /** Pantalla que la base solo deja usar a Admin: se ve en los editores, no se da. */
  soloAdmin?: boolean
  /** Acción que va con una pantalla: en los editores se ve y vale solo con esa pantalla tildada. */
  pantalla?: string
  /**
   * G9: Admin no la tiene por ser Admin; se da por persona (nunca por rol) y solo
   * quien la tiene la da o la saca. En el editor de usuarios va en un bloque aparte.
   */
  reservada?: boolean
}

/** Clave de la pantalla de un módulo de MODULOS. */
export function clavePantalla(moduloKey: string): string {
  return `pantalla:${moduloKey}`
}

const PANTALLAS: PermisoCatalogo[] = MODULOS.filter(m => !m.permisos).map(m => ({
  clave: clavePantalla(m.key),
  tipo: 'pantalla',
  area: m.key === 'tareas' ? null : 'administracion',
  nombre: m.label,
  seccion: m.section,
  soloAdmin: m.soloAdmin === true,
}))

export const ACCIONES = {
  verPlataCompras: 'compras.ver_plata',
  facturasCompras: 'compras.facturas',
  corregirCargasFabrica: 'fabrica.corregir_cargas_viejas',
  gestionarUsuarios: 'usuarios.gestionar',
  verTodasLasTareas: 'tareas.ver_todas',
  editarListasSupervision: 'supervision.editar_listas',
  cargarGastos: 'gastos.cargar',
  cargarGastosLocal: 'gastos.cargar_local',
  pagarGastos: 'gastos.pagar',
  anularGastos: 'gastos.anular',
  cerrarMesGastos: 'gastos.cerrar_mes',
  reabrirMesGastos: 'gastos.reabrir_mes',
  editarPlanCuentas: 'plan_cuentas.editar',
  verTesoreria: 'tesoreria.ver',
  gestionarTesoreria: 'tesoreria.gestionar',
  verCuentaCorrienteClientes: 'clientes.ver_cc',
} as const

const LISTA_ACCIONES: PermisoCatalogo[] = [
  {
    clave: ACCIONES.cargarGastosLocal, tipo: 'accion', area: 'locales', nombre: 'Cargar los gastos en efectivo de su local',
    ayuda: 'Para los locales que no usan Fudo (Goya, Ituzaingó): cargar lo que se paga con la caja del local. Solo ve y carga los de su local; Administración los clasifica.',
  },
  {
    clave: ACCIONES.verPlataCompras, tipo: 'accion', area: 'administracion', nombre: 'Ver la plata de Compras',
    ayuda: 'Precios, facturas, gasto por proveedor, deuda, cuenta corriente y notas de crédito.',
  },
  {
    clave: ACCIONES.facturasCompras, tipo: 'accion', area: 'administracion', nombre: 'Facturas y notas de crédito',
    ayuda: 'Cargar, confirmar y anular facturas y notas de crédito, y resolver diferencias de precio.',
  },
  {
    clave: ACCIONES.corregirCargasFabrica, tipo: 'accion', area: 'fabrica', nombre: 'Corregir cargas viejas de Fábrica',
    ayuda: 'Editar y borrar producción, congelados y devoluciones de días anteriores (sin esto, solo hoy y ayer).',
  },
  {
    clave: ACCIONES.editarListasSupervision, tipo: 'accion', area: 'administracion', nombre: 'Editar las listas de Supervisión',
    ayuda: 'Lugares (sucursales, fábrica y depósito), ítems y parámetros del checklist.', pantalla: 'pantalla:supervision',
  },
  {
    clave: ACCIONES.cargarGastos, tipo: 'accion', area: 'administracion', nombre: 'Cargar y editar gastos',
    ayuda: 'Cargar gastos y notas de crédito, adjuntar comprobantes, actualizar Fudo y elegir el mes de los que quedaron en espera.', pantalla: 'pantalla:gastos',
  },
  {
    clave: ACCIONES.pagarGastos, tipo: 'accion', area: 'administracion', nombre: 'Pagar gastos',
    ayuda: 'Registrar pagos desde la agenda, de uno o varios gastos, y confirmar débitos.', pantalla: 'pantalla:gastos',
  },
  {
    clave: ACCIONES.anularGastos, tipo: 'accion', area: 'administracion', nombre: 'Anular gastos y pagos',
    ayuda: 'Anular con motivo un gasto o un pago. Queda en el historial.', pantalla: 'pantalla:gastos',
  },
  {
    clave: ACCIONES.cerrarMesGastos, tipo: 'accion', area: 'administracion', nombre: 'Cerrar meses',
    ayuda: 'Cierra los meses y pide que se reabran. Viene con Admin y se le puede quitar a una persona.',
    soloAdmin: true, reservada: true,
  },
  {
    clave: ACCIONES.reabrirMesGastos, tipo: 'accion', area: 'administracion', nombre: 'Reabrir meses',
    ayuda: 'Reabre un mes cerrado y responde los pedidos para reabrirlo. Es del dueño.', reservada: true,
  },
  {
    clave: ACCIONES.editarPlanCuentas, tipo: 'accion', area: 'administracion', nombre: 'Editar el plan de cuentas',
    ayuda: 'Agregar, cambiar, apagar y borrar cuentas, y elegir qué suma en el Resumen por local. Es del dueño.',
    pantalla: 'pantalla:plan_cuentas', reservada: true,
  },
  {
    clave: ACCIONES.verTesoreria, tipo: 'accion', area: 'administracion', nombre: 'Ver cuentas, saldos, cheques y cobros',
    ayuda: 'Saldo de cada cuenta, movimientos, cheques y cobros, sin cambiar nada.',
  },
  {
    clave: ACCIONES.gestionarTesoreria, tipo: 'accion', area: 'administracion', nombre: 'Registrar cobros, movimientos, ajustes y cheques',
    ayuda: 'Cobros, plata entre cuentas, ajustes contra el saldo real, clientes y cheques.',
  },
  {
    clave: ACCIONES.verCuentaCorrienteClientes, tipo: 'accion', area: 'administracion', nombre: 'Ver la cuenta corriente de los clientes',
    ayuda: 'Cuánto debe cada cliente y desde cuándo (Tesorería › Clientes), sin registrar cobros. Pensado para el mayorista.',
  },
  {
    clave: ACCIONES.gestionarUsuarios, tipo: 'accion', area: null, nombre: 'Gestionar usuarios y roles',
    ayuda: 'Crear usuarios, cambiar roles, permisos y sucursales. No se puede dar lo que uno no tiene.',
  },
  {
    clave: ACCIONES.verTodasLasTareas, tipo: 'accion', area: null, nombre: 'Ver todas las tareas',
    ayuda: 'La vista con las tareas de todos, no solo las propias.',
  },
]

export const CATALOGO: PermisoCatalogo[] = [...PANTALLAS, ...LISTA_ACCIONES]

const POR_CLAVE = new Map(CATALOGO.map(p => [p.clave, p]))

export function permisoDelCatalogo(clave: string): PermisoCatalogo | undefined {
  return POR_CLAVE.get(clave)
}
