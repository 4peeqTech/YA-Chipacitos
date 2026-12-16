// Chequeo del resolver de permisos (épica roles, T1). Correr con: npx tsx lib/permisos/_check_resolver.ts
import { MODULOS } from '@/lib/modulos'
import { ACCIONES, CATALOGO, clavePantalla } from './catalogo'
import { ajustesMinimos, resolverAcceso, type EntradaAcceso } from './resolver'
import { accesoSegunReglaVieja, comparable, diferencias } from './equivalencia'

let fallos = 0
function igual(nombre: string, real: unknown, esperado: unknown) {
  const ok = JSON.stringify(real) === JSON.stringify(esperado)
  if (!ok) fallos++
  console.log(`${ok ? 'OK ' : 'MAL'} ${nombre}${ok ? '' : ` → ${JSON.stringify(real)} (esperado ${JSON.stringify(esperado)})`}`)
}

const p = clavePantalla
const base: EntradaAcceso = { esAdmin: false, rolAreas: [], rolPermisos: [], ajustes: [], sucursales: [] }
const permisos = (e: EntradaAcceso) => [...resolverAcceso(e).permisos].sort()

// Catálogo
igual('catálogo sin claves repetidas', new Set(CATALOGO.map(x => x.clave)).size, CATALOGO.length)
igual('cada módulo de MODULOS es una pantalla', MODULOS.filter(m => !m.permisos).every(m => CATALOGO.some(x => x.clave === p(m.key))), true)
igual('acciones del catálogo', CATALOGO.filter(x => x.tipo === 'accion').map(x => x.clave).sort(), Object.values(ACCIONES).sort())

// Resolver
igual('defaults del rol', permisos({ ...base, rolAreas: ['administracion'], rolPermisos: [p('gastos'), p('tareas')] }), [p('gastos'), p('tareas')])
igual('agregar suma', permisos({ ...base, rolAreas: ['administracion'], rolPermisos: [p('gastos')], ajustes: [{ permiso: p('resumen'), efecto: 'agregar' }] }), [p('gastos'), p('resumen')])
igual('quitar saca un default', permisos({ ...base, rolAreas: ['administracion'], rolPermisos: [p('gastos'), p('resumen')], ajustes: [{ permiso: p('resumen'), efecto: 'quitar' }] }), [p('gastos')])
igual('pantalla de un área que no tiene no cuenta', permisos({ ...base, rolAreas: ['fabrica'], rolPermisos: [p('gastos')] }), [])
igual('Tareas es transversal', permisos({ ...base, rolAreas: ['locales'], ajustes: [{ permiso: p('tareas'), efecto: 'agregar' }] }), [p('tareas')])
igual('acción de Fábrica con el área', permisos({ ...base, rolAreas: ['fabrica'], rolPermisos: [ACCIONES.corregirCargasFabrica] }), [ACCIONES.corregirCargasFabrica])
igual('acción de Fábrica sin el área no cuenta', permisos({ ...base, rolAreas: ['locales'], rolPermisos: [ACCIONES.corregirCargasFabrica] }), [])
igual('clave fuera del catálogo no cuenta', permisos({ ...base, rolAreas: ['administracion'], rolPermisos: ['pantalla:fudo'] }), [])
igual('la persona no suma áreas', resolverAcceso({ ...base, rolAreas: ['locales'], ajustes: [{ permiso: p('gastos'), efecto: 'agregar' }] }).areas, ['locales'])
const admin = resolverAcceso({ ...base, esAdmin: true, rolAreas: ['administracion', 'locales', 'deposito', 'fabrica'] })
igual('admin: todo el catálogo menos las reservadas', admin.permisos.size, CATALOGO.filter(x => !x.reservada).length)
// G9: las reservadas van como en cualquier rol, también para Admin.
const adminRol = { ...base, esAdmin: true, rolAreas: ['administracion'] as EntradaAcceso['rolAreas'], rolPermisos: [ACCIONES.cerrarMesGastos] }
igual('admin: «Cerrar meses» viene con el rol', resolverAcceso(adminRol).permisos.has(ACCIONES.cerrarMesGastos), true)
igual('admin: «Reabrir meses» no viene por ser Admin', resolverAcceso(adminRol).permisos.has(ACCIONES.reabrirMesGastos), false)
igual('admin: se le quita «Cerrar meses»', resolverAcceso({ ...adminRol, ajustes: [{ permiso: ACCIONES.cerrarMesGastos, efecto: 'quitar' }] }).permisos.has(ACCIONES.cerrarMesGastos), false)
igual('admin: se le suma «Reabrir meses»', resolverAcceso({ ...adminRol, ajustes: [{ permiso: ACCIONES.reabrirMesGastos, efecto: 'agregar' }] }).permisos.has(ACCIONES.reabrirMesGastos), true)
igual('otro rol: «Reabrir meses» por persona', permisos({ ...base, rolAreas: ['administracion'], ajustes: [{ permiso: ACCIONES.reabrirMesGastos, efecto: 'agregar' }] }), [ACCIONES.reabrirMesGastos])
igual('admin: un "quitar" no lo afecta', resolverAcceso({ ...base, esAdmin: true, rolAreas: ['administracion'], ajustes: [{ permiso: p('gastos'), efecto: 'quitar' }] }).permisos.has(p('gastos')), true)

// Ajustes mínimos: ida y vuelta
const rolDefaults = [p('gastos'), p('tareas')]
const deseados = [p('tareas'), p('resumen'), p('posberry')]
const ajustes = ajustesMinimos(rolDefaults, deseados)
igual('ajustes mínimos', ajustes, [
  { permiso: p('posberry'), efecto: 'agregar' }, { permiso: p('resumen'), efecto: 'agregar' }, { permiso: p('gastos'), efecto: 'quitar' },
])
igual('ajustes mínimos reconstruyen lo deseado', permisos({ ...base, rolAreas: ['administracion'], rolPermisos: rolDefaults, ajustes }), [...deseados].sort())

// Equivalencia con la regla vieja
const viejoSquad = accesoSegunReglaVieja('squad', ['tareas', 'gastos', 'integraciones_fudo', 'fudo'])
igual('regla vieja: roles con módulos ignoran soloAdmin y claves viejas', viejoSquad, { areas: ['administracion'], pantallas: [p('gastos'), p('tareas')] })
igual('regla vieja: operativo solo cuenta Tareas', accesoSegunReglaVieja('supervisor_fabrica', ['dashboard', 'tareas']), { areas: ['fabrica'], pantallas: [p('tareas')] })
const nuevoSquad = resolverAcceso({ ...base, rolAreas: ['administracion'], rolPermisos: [p('tareas')], ajustes: [{ permiso: p('gastos'), efecto: 'agregar' }] })
igual('equivalentes: sin diferencias', diferencias(viejoSquad, comparable(nuevoSquad)), [])
igual('diferencias legibles', diferencias(viejoSquad, comparable(resolverAcceso({ ...base, rolAreas: ['administracion'], rolPermisos: [p('tareas')] }))), [`pierde pantallas: ${p('gastos')}`])
igual('admin viejo = admin nuevo', diferencias(accesoSegunReglaVieja('admin', []), comparable(admin)), [])

if (fallos) { console.error(`\n${fallos} fallos`); process.exit(1) }
console.log('\nTodos los casos OK')
