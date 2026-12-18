// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { lunesDe, previsualizar, sumarDias, textoSemana } from './liquidacion.ts'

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
