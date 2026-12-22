// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { agruparGastos, estadoResultados, sumarGastos, tableroDeUnidad } from './estadoResultados.ts'

const cuentas = [
  { codigo: 'CI', nombre: 'Compra interna', tablero_locales: 'Compras a fábrica', tablero_fabrica: '—' },
  { codigo: 'MP', nombre: 'Harina', tablero_locales: 'Otras compras', tablero_fabrica: 'Materia prima e insumos' },
  { codigo: 'SU', nombre: 'Sueldos', tablero_locales: 'Sueldos', tablero_fabrica: 'Personal (unidad Adm. central → «Adm. central, marketing y otros»)' },
  { codigo: 'AL', nombre: 'Alquiler', tablero_locales: 'Alquiler', tablero_fabrica: 'Servicios y alquiler' },
  { codigo: 'RE', nombre: 'Retiros', tablero_locales: '¿Y la plata?: retiros del socio', tablero_fabrica: '¿Y la plata?: retiros del socio' },
  { codigo: 'NV', nombre: 'Sin tablero', tablero_locales: null, tablero_fabrica: null },
  { codigo: 'NU', nombre: 'Agrupación nueva', tablero_locales: 'Marketing', tablero_fabrica: 'Marketing' },
]
const reglas = [
  { tablero: 'locales', agrupacion: 'Compras a fábrica', comportamiento: 'variable', orden: 1 },
  { tablero: 'locales', agrupacion: 'Otras compras', comportamiento: 'variable', orden: 2 },
  { tablero: 'locales', agrupacion: 'Sueldos', comportamiento: 'fijo', orden: 10 },
  { tablero: 'locales', agrupacion: 'Alquiler', comportamiento: 'fijo', orden: 12 },
  { tablero: 'locales', agrupacion: '¿Y la plata?: retiros del socio', comportamiento: 'fuera', orden: 93 },
  { tablero: 'fabrica', agrupacion: 'Materia prima e insumos', comportamiento: 'variable', orden: 1 },
  { tablero: 'fabrica', agrupacion: 'Personal (unidad Adm. central → «Adm. central, marketing y otros»)', comportamiento: 'fijo', orden: 10 },
  { tablero: 'fabrica', agrupacion: 'Servicios y alquiler', comportamiento: 'fijo', orden: 11 },
  { tablero: 'fabrica', agrupacion: '—', comportamiento: 'fuera', orden: 99 },
]
const tipos = { 'YA! VERA': 'local', 'YA! FABRICA': 'fabrica', 'ADMINISTRACION': 'administracion', 'CHURROS TUBO': 'churreria' }
const f = (unidad, cuenta, costo, uso_gastos = 'gasto') => ({ unidad, cuenta, uso_gastos, costo })

test('la fábrica, el depósito y la administración usan el tablero de fábrica; el resto, el de locales', () => {
  assert.equal(tableroDeUnidad('fabrica'), 'fabrica')
  assert.equal(tableroDeUnidad('deposito'), 'fabrica')
  assert.equal(tableroDeUnidad('administracion'), 'fabrica')
  assert.equal(tableroDeUnidad('local'), 'locales')
  assert.equal(tableroDeUnidad('churreria'), 'locales')
  assert.equal(tableroDeUnidad(undefined), 'locales')
})

test('un local: variables y fijos por agrupación, en el orden de la tabla', () => {
  const g = agruparGastos([
    f('YA! VERA', 'AL', 300), f('YA! VERA', 'CI', 1000, 'compra_interna'), f('YA! VERA', 'MP', 150.5),
    f('YA! VERA', 'SU', 500), f('YA! VERA', 'CI', 200.25, 'compra_interna'),
  ], cuentas, reglas, tipos)['YA! VERA']
  assert.deepEqual(g.variables, [{ nombre: 'Compras a fábrica', total: 1200.25, orden: 1 }, { nombre: 'Otras compras', total: 150.5, orden: 2 }])
  assert.deepEqual(g.fijos, [{ nombre: 'Sueldos', total: 500, orden: 10 }, { nombre: 'Alquiler', total: 300, orden: 12 }])
  assert.deepEqual(g.sinClasificar, [])
  assert.equal(g.fuera, 0)
})

test('la misma cuenta en la fábrica cae en la agrupación de fábrica, sin el paréntesis', () => {
  const g = agruparGastos([f('YA! FABRICA', 'MP', 800), f('YA! FABRICA', 'SU', 400), f('ADMINISTRACION', 'SU', 100)], cuentas, reglas, tipos)
  assert.deepEqual(g['YA! FABRICA'].variables, [{ nombre: 'Materia prima e insumos', total: 800, orden: 1 }])
  assert.deepEqual(g['YA! FABRICA'].fijos, [{ nombre: 'Personal', total: 400, orden: 10 }])
  assert.deepEqual(g['ADMINISTRACION'].fijos, [{ nombre: 'Personal', total: 100, orden: 10 }])
})

test('sin cuenta, cuenta sin agrupación y agrupación sin marcar van a «sin clasificar»', () => {
  const g = agruparGastos([
    f('YA! VERA', null, 50, null), f('YA! VERA', null, 25, null), f('YA! VERA', 'NV', 70), f('YA! VERA', 'NU', 90), f('YA! VERA', 'XX', 5),
  ], cuentas, reglas, tipos)['YA! VERA']
  assert.deepEqual(g.sinClasificar, [
    { nombre: '«Marketing» sin marcar en el tablero', total: 90, orden: 0 },
    { nombre: 'Sin cuenta', total: 75, orden: 0 },
    { nombre: 'NV Sin tablero', total: 70, orden: 0 },
    { nombre: 'XX', total: 5, orden: 0 },
  ])
  assert.deepEqual(g.variables, [])
  assert.deepEqual(g.fijos, [])
})

test('fuera del resultado: agrupaciones «fuera» y otros pagos; lo que es solo para el IVA no cuenta', () => {
  const g = agruparGastos([
    f('YA! VERA', 'RE', 1000), f('YA! VERA', 'AL', 40, 'otro_pago'), f('YA! VERA', 'AL', 999, 'solo_iva'), f('YA! FABRICA', 'CI', 7),
    f(null, 'AL', 3),
  ], cuentas, reglas, tipos)
  assert.equal(g['YA! VERA'].fuera, 1040)
  assert.deepEqual(g['YA! VERA'].fijos, [])
  assert.equal(g['YA! FABRICA'].fuera, 7)
  assert.equal(Object.keys(g).length, 2)
})

test('la nota de crédito resta; los importes llegan como texto desde la base', () => {
  const g = agruparGastos([f('YA! VERA', 'AL', '300.10'), f('YA! VERA', 'AL', '-100.05')], cuentas, reglas, tipos)['YA! VERA']
  assert.deepEqual(g.fijos, [{ nombre: 'Alquiler', total: 200.05, orden: 12 }])
})

test('estado de resultados: ventas − variables = contribución (y %), − fijos = resultado; sin clasificar aparte', () => {
  const g = { variables: [{ nombre: 'Compras a fábrica', total: 400, orden: 1 }], fijos: [{ nombre: 'Sueldos', total: 350, orden: 10 }, { nombre: 'Alquiler', total: 100.5, orden: 12 }], sinClasificar: [{ nombre: 'Sin cuenta', total: 80, orden: 0 }], fuera: 20 }
  assert.deepEqual(estadoResultados(1000, g), {
    ventas: 1000, variables: 400, contribucion: 600, margen: 60, fijos: 450.5, resultado: 149.5, sinClasificar: 80, fuera: 20,
  })
})

test('sin ventas conocidas no hay contribución ni resultado; con ventas en 0 no hay %', () => {
  const g = { variables: [{ nombre: 'X', total: 10, orden: 1 }], fijos: [], sinClasificar: [], fuera: 0 }
  const e = estadoResultados(null, g)
  assert.equal(e.contribucion, null)
  assert.equal(e.resultado, null)
  assert.equal(e.margen, null)
  assert.equal(e.variables, 10)
  const cero = estadoResultados(0, g)
  assert.equal(cero.contribucion, -10)
  assert.equal(cero.resultado, -10)
  assert.equal(cero.margen, null)
})

test('el margen se redondea a un decimal y puede ser negativo', () => {
  const g = { variables: [{ nombre: 'X', total: 2000, orden: 1 }], fijos: [], sinClasificar: [], fuera: 0 }
  assert.equal(estadoResultados(3000, g).margen, 33.3)
  assert.equal(estadoResultados(1500, g).margen, -33.3)
})

test('total del grupo: suma las agrupaciones de igual nombre y mantiene el orden', () => {
  const vera = { variables: [{ nombre: 'Compras a fábrica', total: 1000, orden: 1 }], fijos: [{ nombre: 'Alquiler', total: 300, orden: 12 }], sinClasificar: [{ nombre: 'Sin cuenta', total: 5, orden: 0 }], fuera: 10 }
  const goya = { variables: [{ nombre: 'Compras a fábrica', total: 500.5, orden: 1 }, { nombre: 'Otras compras', total: 50, orden: 2 }], fijos: [], sinClasificar: [{ nombre: 'Sin cuenta', total: 2, orden: 0 }, { nombre: 'NV Sin tablero', total: 9, orden: 0 }], fuera: 0 }
  const fabrica = { variables: [{ nombre: 'Materia prima e insumos', total: 700, orden: 1 }], fijos: [{ nombre: 'Personal', total: 900, orden: 10 }], sinClasificar: [], fuera: 1 }
  const t = sumarGastos([vera, goya, fabrica])
  assert.deepEqual(t.variables, [
    { nombre: 'Compras a fábrica', total: 1500.5, orden: 1 },
    { nombre: 'Materia prima e insumos', total: 700, orden: 1 },
    { nombre: 'Otras compras', total: 50, orden: 2 },
  ])
  assert.deepEqual(t.fijos, [{ nombre: 'Personal', total: 900, orden: 10 }, { nombre: 'Alquiler', total: 300, orden: 12 }])
  assert.deepEqual(t.sinClasificar, [{ nombre: 'NV Sin tablero', total: 9, orden: 0 }, { nombre: 'Sin cuenta', total: 7, orden: 0 }])
  assert.equal(t.fuera, 11)
})

test('compra interna en el grupo: lo que la fábrica vende a los locales y lo que ellos le compran se compensan', () => {
  // La fábrica vende 1000 a clientes y 400 a Vera; Vera vende 900 y le compra 400 a la fábrica.
  const fabrica = { variables: [{ nombre: 'Materia prima e insumos', total: 600, orden: 1 }], fijos: [], sinClasificar: [], fuera: 0 }
  const vera = { variables: [{ nombre: 'Compras a fábrica', total: 400, orden: 1 }], fijos: [], sinClasificar: [], fuera: 0 }
  const grupo = estadoResultados(1400 + 900, sumarGastos([fabrica, vera]))
  const sinInterno = estadoResultados(1000 + 900, { ...sumarGastos([fabrica]), fuera: 0 })
  assert.equal(grupo.resultado, sinInterno.resultado)
  assert.equal(grupo.resultado, 1300)
})
