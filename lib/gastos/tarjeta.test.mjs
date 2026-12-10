// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { cuotasDeCompra, nombreMesCorto } from './tarjeta.ts'

const ver = cs => cs.map(c => `${c.nro}:${c.mes}:${c.importe}`).join(' ')

test('cuotasDeCompra: sin día de cierre, desde el mes siguiente (las mismas reglas que pagos_registrar)', () => {
  assert.equal(ver(cuotasDeCompra(120000, 6, '2026-12-05', null)),
    '1:2027-01-01:20000 2:2027-02-01:20000 3:2027-03-01:20000 4:2027-04-01:20000 5:2027-05-01:20000 6:2027-06-01:20000')
})

test('cuotasDeCompra: el redondeo va en la última; antes del cierre arranca el mismo mes', () => {
  assert.equal(ver(cuotasDeCompra(100000, 3, '2026-12-05', 20)), '1:2026-12-01:33333.33 2:2027-01-01:33333.33 3:2027-02-01:33333.34')
  assert.equal(ver(cuotasDeCompra(5000, 1, '2026-12-20', 20)), '1:2027-01-01:5000')
})

test('cuotasDeCompra: fuera de 1 a 24 o sin importe, nada', () => {
  assert.deepEqual(cuotasDeCompra(1000, 0, '2026-12-05', null), [])
  assert.deepEqual(cuotasDeCompra(1000, 25, '2026-12-05', null), [])
  assert.deepEqual(cuotasDeCompra(0, 3, '2026-12-05', null), [])
})

test('nombreMesCorto: «ene 2027»', () => {
  assert.equal(nombreMesCorto('2027-01-01'), 'ene 2027')
  assert.equal(nombreMesCorto('2026-12-01'), 'dic 2026')
})
