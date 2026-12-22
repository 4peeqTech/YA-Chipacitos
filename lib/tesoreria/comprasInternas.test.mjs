// De quién es cada compra interna que el local cargó en Fudo (T12). Correr: npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { origenDeCompras } from './comprasInternas.ts'

const c = (o = {}) => ({ id: 'a', local: 'YA! VERA', fecha: '2026-12-15', monto: 333379.68, proveedor: 'Sucursal Ya! Chipacitos', ...o })
const fa = (o = {}) => ({ local: 'YA! VERA', fecha: '2026-12-15', total: 333379.68, es_nc: false, ...o })

test('el mayorista es la fábrica, con o sin factura', () => {
  assert.deepEqual(origenDeCompras([c({ proveedor: 'Mayorista Ya! Chipacitos' }), c({ id: 'b', proveedor: 'Ya! Mayorista' })], []), { a: 'fabrica', b: 'fabrica' })
})
test('Churros Tubo es la churrería, escrito como sea', () => {
  assert.deepEqual(origenDeCompras([c({ proveedor: 'Churros Tubo' }), c({ id: 'b', proveedor: ' CHURROS  TUBO ' })], []), { a: 'churreria', b: 'churreria' })
})
test('«Sucursal Ya!» es la fábrica si Posberry le facturó lo mismo ese día', () => {
  assert.deepEqual(origenDeCompras([c()], [fa()]), { a: 'fabrica' })
})
test('«Sucursal Ya!» sin esa factura es una compra a otro local', () => {
  assert.deepEqual(origenDeCompras([c()], []), { a: 'otro_local' })
  assert.deepEqual(origenDeCompras([c()], [fa({ local: 'YA! GOYA' })]), { a: 'otro_local' })
  assert.deepEqual(origenDeCompras([c()], [fa({ fecha: '2026-12-16' })]), { a: 'otro_local' })
  assert.deepEqual(origenDeCompras([c()], [fa({ total: 333000 })]), { a: 'otro_local' })
  assert.deepEqual(origenDeCompras([c()], [fa({ es_nc: true })]), { a: 'otro_local' })
})
test('«Sucursal Ya!»: los centavos de redondeo de Posberry no la separan de su factura', () => {
  assert.deepEqual(origenDeCompras([c()], [fa({ total: 333379.94 })]), { a: 'fabrica' })
  assert.deepEqual(origenDeCompras([c()], [fa({ total: 333381 })]), { a: 'otro_local' })
})
test('una factura respalda una sola compra', () => {
  assert.deepEqual(origenDeCompras([c(), c({ id: 'b' })], [fa()]), { a: 'fabrica', b: 'otro_local' })
})
test('sin proveedor, es de la fábrica', () => {
  assert.deepEqual(origenDeCompras([c({ proveedor: null })], []), { a: 'fabrica' })
})
