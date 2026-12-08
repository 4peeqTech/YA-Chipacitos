// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { formatearImporte, formatearTipeo, leerImporte, posicionDeSignificativos, significativosAntes } from './importe.ts'

test('formatearImporte: miles y dos decimales (A3)', () => {
  assert.equal(formatearImporte(1500000), '1.500.000,00')
  assert.equal(formatearImporte(0), '0,00')
  assert.equal(formatearImporte(1234.5), '1.234,50')
  assert.equal(formatearImporte(99.999), '100,00')
  assert.equal(formatearImporte(1234.5678, 3), '1.234,568')
})

test('formatearTipeo: puntos de miles mientras se escribe', () => {
  assert.equal(formatearTipeo('1500000'), '1.500.000')
  assert.equal(formatearTipeo('1.500.0001'), '15.000.001')
  assert.equal(formatearTipeo('1500,5'), '1.500,5')
  assert.equal(formatearTipeo('1500,567'), '1.500,56')
  assert.equal(formatearTipeo('1500,'), '1.500,')
  assert.equal(formatearTipeo(',5'), '0,5')
  assert.equal(formatearTipeo('0012'), '12')
  assert.equal(formatearTipeo(''), '')
  assert.equal(formatearTipeo('abc'), '')
})

test('formatearTipeo: un punto al final sin coma es la coma decimal', () => {
  assert.equal(formatearTipeo('1500.'), '1.500,')
  assert.equal(formatearTipeo('1.500,5.'), '1.500,5')
  assert.equal(formatearTipeo('1500.', 0), '1.500')
})

test('formatearTipeo: sin decimales', () => {
  assert.equal(formatearTipeo('1500,5', 0), '1.500')
})

test('leerImporte: lo que muestra el campo', () => {
  assert.equal(leerImporte('1.500.000'), 1500000)
  assert.equal(leerImporte('1.500.000,00'), 1500000)
  assert.equal(leerImporte('1.500,5'), 1500.5)
  assert.equal(leerImporte('1.500,'), 1500)
  assert.equal(leerImporte('0,5'), 0.5)
  assert.equal(leerImporte(''), null)
  assert.equal(leerImporte('   '), null)
})

test('leerImporte: lo pegado de otro lado', () => {
  assert.equal(leerImporte('$ 1.500.000,50'), 1500000.5)
  assert.equal(leerImporte('1,500,000.50'), 1500000.5)
  assert.equal(leerImporte('1500000.50'), 1500000.5)
  assert.equal(leerImporte('1500000'), 1500000)
  assert.equal(leerImporte('$1500'), 1500)
  assert.equal(leerImporte('hola'), null)
  assert.equal(leerImporte('-500'), null)
})

test('cursor: conserva los dígitos que tenía antes', () => {
  // «1500|000» (6 caracteres antes) → «1.500|.000»
  const antes = significativosAntes('1500000', 4)
  assert.equal(antes, 4)
  assert.equal(posicionDeSignificativos('1.500.000', antes), 5)
  assert.equal(posicionDeSignificativos('1.500.000', 0), 0)
  assert.equal(posicionDeSignificativos('1.500.000', 99), 9)
  assert.equal(significativosAntes('1.500,5', 7), 6)
  assert.equal(posicionDeSignificativos('1.500,5', 6), 7)
})
