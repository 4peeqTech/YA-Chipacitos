// npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { aplicacionesCobro, comprobanteTexto, propuestaInicial } from './cuentaCorriente.ts'

const f = (id, pendiente, fecha, tipo = 'FCA') => ({ id, tipo, es_nc: tipo.startsWith('NC'), punto_venta: 8, numero: 1, fecha, total: Math.abs(pendiente), pendiente, dias: 0 })
const facturas = [
  f('vieja', 100000, '2026-10-01'),
  f('nueva', 50000, '2026-12-01', 'FCB'),
  f('nc', -10000, '2026-11-15', 'NCA'),
]
const todas = propuestaInicial(facturas)

test('aplicacionesCobro: la NC primero y después la más vieja (misma regla que cobros en la base)', () => {
  const r = aplicacionesCobro(facturas, todas, 90000)
  assert.deepEqual(r.aplicaciones, [{ facturaId: 'nc', monto: -10000 }, { facturaId: 'vieja', monto: 100000 }])
  assert.equal(r.aCuenta, 0)
})

test('aplicacionesCobro: lo que sobra queda a cuenta', () => {
  const r = aplicacionesCobro(facturas, todas, 200000)
  assert.deepEqual(r.aplicaciones.map(a => a.monto), [-10000, 100000, 50000])
  assert.equal(r.aCuenta, 60000)
})

test('aplicacionesCobro: a la que no le llega no se le aplica nada', () => {
  const r = aplicacionesCobro(facturas, todas, 40000)
  assert.deepEqual(r.aplicaciones, [{ facturaId: 'nc', monto: -10000 }, { facturaId: 'vieja', monto: 50000 }])
  assert.equal(r.aCuenta, 0)
})

test('aplicacionesCobro: solo lo elegido', () => {
  const r = aplicacionesCobro(facturas, new Set(['nueva']), 30000)
  assert.deepEqual(r.aplicaciones, [{ facturaId: 'nueva', monto: 30000 }])
  assert.equal(r.aCuenta, 0)
})

test('aplicacionesCobro: una NC sola no se aplica (queda todo a cuenta)', () => {
  const r = aplicacionesCobro(facturas, new Set(['nc']), 5000)
  assert.deepEqual(r.aplicaciones, [])
  assert.equal(r.aCuenta, 5000)
})

test('aplicacionesCobro: nada elegido, todo a cuenta', () => {
  assert.deepEqual(aplicacionesCobro(facturas, new Set(), 1234.5), { aplicaciones: [], aCuenta: 1234.5 })
})

test('comprobanteTexto', () => {
  assert.equal(comprobanteTexto({ tipo: 'FCA', punto_venta: 8, numero: 2077 }), 'Factura A 0008-00002077')
  assert.equal(comprobanteTexto({ tipo: 'PSP', punto_venta: 8, numero: 12 }), 'Comprobante sin factura 0008-00000012')
})

test('aplicacionesCobro: una NC más grande que las facturas se usa en parte (QA 15-12)', () => {
  const fs = [f('nc', -10000, '2026-11-01', 'NCA'), f('fca', 3000, '2026-11-10')]
  const r = aplicacionesCobro(fs, propuestaInicial(fs), 5000)
  assert.deepEqual(r.aplicaciones, [{ facturaId: 'nc', monto: -3000 }, { facturaId: 'fca', monto: 3000 }])
  assert.equal(r.aCuenta, 5000)
})

test('aplicacionesCobro: dos NC que superan la factura: se usa la primera y la segunda en parte', () => {
  const fs = [f('nc1', -2000, '2026-10-01', 'NCA'), f('nc2', -5000, '2026-10-02', 'NCB'), f('fca', 4000, '2026-11-10')]
  const r = aplicacionesCobro(fs, propuestaInicial(fs), 1000)
  assert.deepEqual(r.aplicaciones, [{ facturaId: 'nc1', monto: -2000 }, { facturaId: 'nc2', monto: -2000 }, { facturaId: 'fca', monto: 4000 }])
  assert.equal(r.aCuenta, 1000)
})

test('aplicacionesCobro: una factura con pendiente negativo (cobrada dos veces) no se toma como NC ni se propone', () => {
  const fs = [f('cobrada-dos-veces', -100000, '2026-10-01', 'FCA'), f('fcb', 50000, '2026-11-01', 'FCB')]
  assert.deepEqual([...propuestaInicial(fs)], ['fcb'])
  const r = aplicacionesCobro(fs, new Set(['cobrada-dos-veces', 'fcb']), 50000)
  assert.deepEqual(r.aplicaciones, [{ facturaId: 'fcb', monto: 50000 }])
  assert.equal(r.aCuenta, 0)
})

test('aplicacionesCobro: una NC ya usada (pendiente 0 o positivo) no se aplica', () => {
  const fs = [f('nc-usada', 0, '2026-10-01', 'NCA'), f('fca', 1000, '2026-11-01')]
  assert.deepEqual([...propuestaInicial(fs)], ['fca'])
})
