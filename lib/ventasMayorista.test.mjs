// Ventas del mayorista y compras de los locales, sin IVA (T12). Correr: npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { comprasALaFabrica, importeSinIva, sumarVentasMayorista } from './ventasMayorista.ts'

const FABRICA = 'YA! FABRICA'
const f = (o = {}) => ({ tipo: 'FCA', neto: 100, total: 121, es_nc: false, anulada: false, local: null, ...o })

test('regla A: la factura fiscal va por el neto', () => {
  assert.equal(importeSinIva(f({ tipo: 'FCA' })), 100)
  assert.equal(importeSinIva(f({ tipo: 'FCB' })), 100)
})

test('regla A: el comprobante sin factura va completo aunque Posberry le desglose impuestos', () => {
  assert.equal(importeSinIva(f({ tipo: 'PSP' })), 121)
})

test('las notas de crédito restan: la fiscal por el neto, la NCP por el total', () => {
  assert.equal(importeSinIva(f({ tipo: 'NCB', es_nc: true })), -100)
  assert.equal(importeSinIva(f({ tipo: 'NCP', es_nc: true })), -121)
})

test('los importes que llegan como texto se suman como números', () => {
  assert.equal(importeSinIva(f({ neto: '82.64', total: '100.00' })), 82.64)
})

test('sin facturas no hay ventas (null, no 0)', () => {
  assert.equal(sumarVentasMayorista([], FABRICA), null)
  assert.equal(sumarVentasMayorista([f({ anulada: true })], FABRICA), null)
})

test('separa clientes de locales y no cuenta las anuladas ni las NC como facturas', () => {
  const r = sumarVentasMayorista([
    f(),
    f({ tipo: 'NCA', es_nc: true, neto: 10, total: 12.1 }),
    f({ tipo: 'PSP', local: 'YA! GOYA', total: 500 }),
    f({ anulada: true, neto: 9999 }),
  ], FABRICA)
  assert.deepEqual(r, { total: 590, aClientes: 90, aLocales: 500, facturas: 2, propias: 0 })
})

test('lo que la fábrica se factura a sí misma no es venta ni compra, y queda a la vista', () => {
  const filas = [f({ tipo: 'PSP', local: FABRICA, total: 542733 }), f({ tipo: 'PSP', local: 'YA! GOYA', total: 100 })]
  assert.deepEqual(sumarVentasMayorista(filas, FABRICA), { total: 100, aClientes: 0, aLocales: 100, facturas: 1, propias: 542733 })
  assert.deepEqual(Object.keys(comprasALaFabrica(filas, FABRICA)), ['YA! GOYA'])
})

test('lo que compra cada local, con la misma regla', () => {
  const r = comprasALaFabrica([
    f({ tipo: 'PSP', local: 'YA! VERA', total: 1000 }),
    f({ tipo: 'NCP', es_nc: true, local: 'YA! VERA', total: 200 }),
    f({ tipo: 'FCA', local: 'YA! CORDOBA' }),
    f({ local: 'YA! CORDOBA', anulada: true }),
    f(),
  ], FABRICA)
  assert.deepEqual(r, { 'YA! VERA': { importe: 800, facturas: 1 }, 'YA! CORDOBA': { importe: 100, facturas: 1 } })
})

test('control cruzado: lo vendido a los locales es la suma de lo que compran', () => {
  const locales = ['YA! VERA', 'YA! GOYA', 'YA! CORDOBA', FABRICA, null]
  const tipos = [['FCA', false], ['PSP', false], ['NCP', true], ['NCB', true], ['FCB', false]]
  const filas = Array.from({ length: 200 }, (_, i) => {
    const [tipo, es_nc] = tipos[i % 5]
    return f({ tipo, es_nc, local: locales[(i * 7) % 5 === 0 ? 0 : i % 4], neto: 1000.33 + i * 3.17, total: 1210.4 + i * 3.83, anulada: i % 17 === 0 })
  })
  const compras = Object.values(comprasALaFabrica(filas, FABRICA)).reduce((s, c) => s + c.importe, 0)
  assert.equal(sumarVentasMayorista(filas, FABRICA).aLocales, Math.round(compras * 100) / 100)
})
