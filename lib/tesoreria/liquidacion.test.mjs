// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { comprasEntre, aPagarElegido, lunesDe, previsualizar, sumarDias, textoSemana, transferenciaSugerida } from './liquidacion.ts'

test('la semana va de lunes a domingo', () => {
  assert.equal(lunesDe('2026-12-14'), '2026-12-14') // lunes
  assert.equal(lunesDe('2026-12-18'), '2026-12-14') // viernes
  assert.equal(lunesDe('2026-12-20'), '2026-12-14') // domingo
  assert.equal(lunesDe('2026-12-21'), '2026-12-21')
  assert.equal(lunesDe('2027-01-01'), '2026-12-28') // cruza el año
  assert.equal(sumarDias('2026-12-28', 6), '2027-01-03')
})

test('textoSemana', () => {
  assert.equal(textoSemana('2026-12-14'), 'del 14 al 20/12')
  assert.equal(textoSemana('2026-12-28'), 'del 28/12 al 03/01')
})

test('previsualizar: paga una parte, justo o de más', () => {
  // Los mismos números que el escenario de la base (Córdoba, semana del 14).
  assert.deepEqual(previsualizar({ aPagar: 2686104.9, efectivo: 300000, transferencia: 100000 }),
    { total: 400000, cubre: 400000, queda: 2286104.9, aFavor: 0 })
  assert.deepEqual(previsualizar({ aPagar: 2286104.9, efectivo: 0, transferencia: 2336104.9 }),
    { total: 2336104.9, cubre: 2286104.9, queda: 0, aFavor: 50000 })
  assert.deepEqual(previsualizar({ aPagar: 0, efectivo: 1000, transferencia: 0 }),
    { total: 1000, cubre: 0, queda: 0, aFavor: 1000 })
})

test('previsualizar no acepta negativos ni deja centavos sueltos', () => {
  assert.deepEqual(previsualizar({ aPagar: 100.005, efectivo: -5, transferencia: 0.1 + 0.2 }),
    { total: 0.3, cubre: 0.3, queda: 99.71, aFavor: 0 })
})

// 22-12: elegir qué compras se pagan y la transferencia sugerida (reunión con Nico del 21-12).
const compras = [
  { gastoId: 'a', fecha: '2026-12-14', saldo: 100000 },
  { gastoId: 'b', fecha: '2026-12-16', saldo: 60000 },
  { gastoId: 'c', fecha: '2026-12-18', saldo: 45000.5 },
]

test('aPagarElegido: suma solo lo elegido y descuenta lo que tenía a favor', () => {
  assert.equal(aPagarElegido(compras, new Set(['a', 'b', 'c']), 0), 205000.5)
  assert.equal(aPagarElegido(compras, new Set(['a', 'c']), 0), 145000.5)
  assert.equal(aPagarElegido(compras, new Set(['b']), 20000), 40000)
})

test('aPagarElegido: lo que tenía a favor nunca deja la deuda en negativo; sin elegir nada es 0', () => {
  assert.equal(aPagarElegido(compras, new Set(['b']), 90000), 0)
  assert.equal(aPagarElegido(compras, new Set(), 0), 0)
})

test('transferenciaSugerida: completa lo que no cubre el efectivo, sin bajar de 0', () => {
  assert.equal(transferenciaSugerida(205000.5, 200000), 5000.5)
  assert.equal(transferenciaSugerida(160000, 100000), 60000)
  assert.equal(transferenciaSugerida(160000, 200000), 0)
  assert.equal(transferenciaSugerida(0, 0), 0)
})

test('transferenciaSugerida: sin cuenta del local para transferir, no sugiere nada', () => {
  assert.equal(transferenciaSugerida(160000, 100000, false), 0)
  assert.equal(transferenciaSugerida(160000, 100000, true), 60000)
})

test('con la transferencia sugerida, la vista previa cubre justo lo elegido', () => {
  const aPagar = aPagarElegido(compras, new Set(['a', 'b']), 10000)
  const v = previsualizar({ aPagar, efectivo: 100000, transferencia: transferenciaSugerida(aPagar, 100000) })
  assert.deepEqual(v, { total: 150000, cubre: 150000, queda: 0, aFavor: 0 })
})

import { comparableConPosberry, controlCruzado, controlPosberry, localesSinCompras } from './liquidacion.ts'

test('control Posberry: iguales no avisa', () => {
  assert.deepEqual(controlPosberry(1000, [{ total: 1000, es_nc: false }]), { fudo: 1000, posberry: 1000, diferencia: 0, porcentaje: 0, avisar: false })
})

test('control Posberry: la NC resta y hasta 1% no avisa', () => {
  const r = controlPosberry(1000, [{ total: 1110, es_nc: false }, { total: 100, es_nc: true }])
  assert.equal(r.posberry, 1010)
  assert.equal(r.diferencia, 10)
  assert.equal(r.porcentaje, 1)
  assert.equal(r.avisar, false)
})

test('control Posberry: más de 1% avisa, para arriba o para abajo', () => {
  assert.equal(controlPosberry(1000, [{ total: 1010.01, es_nc: false }]).avisar, true)
  const menos = controlPosberry(3246525, [{ total: 2700000, es_nc: false }])
  assert.equal(menos.avisar, true)
  assert.equal(menos.diferencia, -546525)
  assert.equal(menos.porcentaje, -16.8)
})

test('control Posberry: sin facturas en la semana es Posberry 0', () => {
  const r = controlPosberry(500, [])
  assert.equal(r.posberry, 0)
  assert.equal(r.porcentaje, -100)
  assert.equal(r.avisar, true)
})

test('control Posberry: sin compras en Fudo avisa solo si Posberry facturó algo', () => {
  assert.deepEqual(controlPosberry(0, []), { fudo: 0, posberry: 0, diferencia: 0, porcentaje: null, avisar: false })
  const r = controlPosberry(0, [{ total: 250, es_nc: false }])
  assert.equal(r.avisar, true)
  assert.equal(r.porcentaje, null)
})

// T12: los churros fuera de la comparación, los locales sin compras y el control por mes.
const pos = (total, es_nc = false) => ({ total, es_nc })

test('control: Córdoba, semana del 12-10, sin los churros no avisa', () => {
  const fudo = comparableConPosberry([{ monto: 3739562, origen: 'fabrica' }, { monto: 104000, origen: 'churreria' }])
  assert.equal(fudo, 3739562)
  assert.equal(controlPosberry(fudo, [pos(3739562)]).avisar, false)
})
test('control: lo comprado a otro local tampoco está en Posberry', () => {
  assert.equal(comparableConPosberry([{ monto: 100, origen: 'fabrica' }, { monto: 13800, origen: 'otro_local' }]), 100)
})

test('locales sin compras en Fudo: los que Posberry facturó y no están en la tabla', () => {
  const r = localesSinCompras(['YA! CORDOBA', 'YA! UNIDAD'], {
    'YA! CORDOBA': [pos(10)], 'YA! UNIDAD': [pos(5)], 'YA! GOYA': [pos(374120)], 'YA! ITUZAINGO': [pos(3000000), pos(57272, true)],
    'YA! SANTA FE': [], 'YA! FABRICA': [pos(97533)],
  }, 'YA! FABRICA')
  assert.deepEqual(r, [{ local: 'YA! ITUZAINGO', total: 2942728 }, { local: 'YA! GOYA', total: 374120 }])
})

test('control por mes: cada local, los que no cargaron nada también, y el total', () => {
  const r = controlCruzado(['YA! VERA', 'YA! GOYA', 'YA! SANTA FE'], { 'YA! VERA': 1000 }, { 'YA! VERA': [pos(1005)], 'YA! GOYA': [pos(500), pos(100, true)] })
  assert.deepEqual(r.filas.map(f => [f.local, f.posberry, f.fudo, f.diferencia, f.avisar]), [
    ['YA! VERA', 1005, 1000, 5, false], ['YA! GOYA', 400, 0, 400, true], ['YA! SANTA FE', 0, 0, 0, false],
  ])
  assert.deepEqual([r.total.posberry, r.total.fudo, r.total.diferencia], [1405, 1000, 405])
})

// R5 (reunión con Ceci, 23-12): elegir las compras de la liquidación por fechas.
test('comprasEntre: las compras de esos días, con los dos extremos incluidos', () => {
  const compras = [['a', '2026-12-13'], ['b', '2026-12-14'], ['c', '2026-12-20'], ['d', '2026-12-21']].map(([gastoId, fecha]) => ({ gastoId, fecha, saldo: 1 }))
  assert.deepEqual([...comprasEntre(compras, '2026-12-14', '2026-12-20')], ['b', 'c'])
  assert.deepEqual([...comprasEntre(compras, '2026-12-01', '2026-12-02')], [])
})
