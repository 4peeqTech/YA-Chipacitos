import { test } from 'node:test'
import assert from 'node:assert/strict'
import { describirCambio, enumerar, leerUso, lineaCambiable, lineaSugerida, nombreLinea, opcionesLinea, textoCargado, textoSigue, vistoDe } from './planEditar.ts'

const nombreDe = c => ({ '5.3.01.03': 'Gas' })[c] ?? c
const cambio = extra => ({ id: 1, tabla: 'plan_cuentas', registro: '5.3.01.02', accion: 'edicion', antes: null, despues: null, en: '', persona: 'Ricardo', nombre: 'Agua', se_deshace: true, ...extra })

test('las líneas se nombran sin la aclaración del Excel y en su orden', () => {
  assert.equal(nombreLinea('Personal (unidad Adm. central → «Adm. central, marketing y otros»)'), 'Personal')
  assert.equal(nombreLinea('—'), 'No suma')
  const lineas = [
    { tablero: 'locales', agrupacion: 'Servicios', comportamiento: 'fijo', orden: 13 },
    { tablero: 'locales', agrupacion: 'Comisiones', comportamiento: 'variable', orden: 3 },
    { tablero: 'fabrica', agrupacion: 'Mantenimiento', comportamiento: 'fijo', orden: 12 },
  ]
  assert.deepEqual(opcionesLinea(lineas, 'locales'), [
    { value: 'Comisiones', label: 'Comisiones', detalle: 'gasto variable' },
    { value: 'Servicios', label: 'Servicios', detalle: 'gasto fijo' },
  ])
})

test('ventas y lo que nunca va al resultado no se cambian', () => {
  for (const l of ['—', 'Ventas', 'Ventas (por canal)', 'No va al resultado', 'No va al Tablero (resultado antes de Ganancias)']) assert.equal(lineaCambiable(l), false, l)
  for (const l of ['Alquiler', '¿Y la plata?: inversiones']) assert.equal(lineaCambiable(l), true, l)
})

test('una cuenta nueva propone la línea que más usa su categoría', () => {
  const c = (padre, l, f, imputable = true) => ({ padre, imputable, tableroLocales: l, tableroFabrica: f })
  const plan = [c('5.3.01', 'Alquiler', 'X'), c('5.3.01', 'Servicios', 'X'), c('5.3.01', 'Servicios', null), c('5.4.01', 'Impuestos', 'Y'), c('5.3.01', 'Z', 'Z', false)]
  assert.equal(lineaSugerida(plan, '5.3.01', 'locales'), 'Servicios')
  assert.equal(lineaSugerida(plan, '5.3.01', 'fabrica'), 'X')
  assert.equal(lineaSugerida(plan, '5.9.99', 'locales'), '')
})

test('el uso separa lo cargado de lo que la va a seguir usando', () => {
  const u = leerUso({ gastos: 3, movimientos: 1, reglas: 2, repite: 1, proveedores: 0, fija: false })
  assert.equal(textoCargado(u), '3 gastos y 1 movimiento de plata')
  assert.equal(textoSigue(u), '2 reglas de Fudo y 1 gasto que se repite')
  assert.equal(textoSigue({ reglas: 1, repite: 2, proveedores: 3 }), '1 regla de Fudo, 2 gastos que se repiten y 3 proveedores')
  assert.equal(textoCargado(leerUso(null)), '')
  assert.equal(leerUso({ fija: null }).fija, false)
  assert.equal(enumerar([null, 'a']), 'a')
})

test('el historial se lee en palabras', () => {
  const d = x => describirCambio(cambio(x), nombreDe)
  assert.deepEqual(d({ accion: 'alta', despues: { nombre: 'Agua' } }), { titulo: 'Agregó «Agua»', detalle: ['Número 5.3.01.02'] })
  assert.equal(d({ accion: 'baja', antes: { nombre: 'Agua' } }).titulo, 'Borró «Agua»')
  assert.deepEqual(d({ antes: { nombre: 'Agua', incluye: null }, despues: { nombre: 'Agua y cloacas', incluye: 'Boletas', incluye_propuesto: false } }).detalle,
    ['Nombre: Agua → Agua y cloacas', 'Qué entra: vacío → Boletas'])
  assert.deepEqual(d({ antes: { tablero_locales: 'Servicios' }, despues: { tablero_locales: '—' } }).detalle, ['Resumen de los locales: Servicios → No suma'])
  assert.deepEqual(d({ antes: { codigo: '5.3.01.16', padre: '5.3.01' }, despues: { codigo: '5.4.01.03', padre: '5.4.01' } }), { titulo: 'Movió «Agua»', detalle: ['Número 5.3.01.16 → 5.4.01.03'] })
  assert.deepEqual(d({ antes: { activa: true }, despues: { activa: false, pasa_a: { cuenta: '5.3.01.03', reglas: ['a', 'b'], repite: [], proveedores: ['x'] } } }),
    { titulo: 'Apagó «Agua»', detalle: ['A «Gas»: 2 reglas de Fudo y 1 proveedor'] })
  assert.deepEqual(d({ antes: { activa: true }, despues: { activa: false } }).detalle, [])
  assert.equal(d({ antes: { activa: false }, despues: { activa: true } }).titulo, 'Encendió «Agua»')
  assert.deepEqual(d({ tabla: 'tablero_comportamiento', registro: 'locales|Alquiler', nombre: 'Alquiler', antes: { comportamiento: 'fijo' }, despues: { comportamiento: 'variable' } }),
    { titulo: 'Cambió la línea «Alquiler» de los locales', detalle: ['Fijo → Variable'] })
})

test('vistoDe: la cuenta como estaba al abrirla, con los nombres de la base y sin tocar los textos', () => {
  const cuenta = { codigo: '5.3.01.02', nombre: 'Agua ', incluye: null, tableroLocales: 'Servicios', tableroFabrica: null, activa: true, orden: 3 }
  assert.deepEqual(vistoDe(cuenta), { nombre: 'Agua ', incluye: null, tablero_locales: 'Servicios', tablero_fabrica: null, activa: true })
})
