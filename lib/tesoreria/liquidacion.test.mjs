// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { aPagarElegido, lunesDe, previsualizar, sumarDias, textoSemana, transferenciaSugerida } from './liquidacion.ts'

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

import { controlPosberry } from './liquidacion.ts'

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
