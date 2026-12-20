// npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { contarComprobantes, posicionIva, ventaConIva } from './iva.ts'

let n = 0
const fila = (lado, tipo, iva, extra = {}) => ({
  lado, tipo, iva,
  razonSocialId: 'razonSocialId' in extra ? extra.razonSocialId : 'rs1',
  razonSocial: 'razonSocialId' in extra && extra.razonSocialId == null ? null : (extra.razonSocial ?? 'YA SRL'),
  condicionIva: 'RI',
  documentoId: `d${++n}`,
  fecha: extra.fecha ?? '2026-11-10',
  numero: null,
  contraparte: 'X',
  unidad: null,
  neto: 'neto' in extra ? extra.neto : 1000,
  percepcion: extra.percepcion ?? 0,
  total: extra.total ?? 1210,
  ...('cantidad' in extra ? { cantidad: extra.cantidad } : {}),
})

test('crédito menos NC, débito menos NC, diferencia a pagar', () => {
  const [r] = posicionIva([
    fila('credito', 'A', 210, { percepcion: 30 }),
    fila('credito', 'NC', 21, { neto: 100 }),
    fila('debito', 'FCA', 500),
    fila('debito', 'FCB', 100),
    fila('debito', 'NCA', 50),
  ])
  assert.equal(r.credito.iva, 189)
  assert.equal(r.credito.percepciones, 30)
  assert.equal(r.credito.total, 219)
  assert.equal(r.debito.iva, 550)
  assert.equal(r.diferencia, 331)
})

test('diferencia negativa: saldo a favor', () => {
  const [r] = posicionIva([fila('credito', 'A', 300), fila('debito', 'FCA', 100)])
  assert.equal(r.diferencia, -200)
})

test('una compra sin desglose no suma y se avisa', () => {
  const [r] = posicionIva([fila('credito', 'A', 0, { neto: null }), fila('credito', 'A', 210)])
  assert.equal(r.credito.iva, 210)
  assert.equal(r.sinDesglose.length, 1)
})

test('las ventas sin factura (PSP, NCP) no llevan IVA: se cuentan aparte', () => {
  assert.equal(ventaConIva('FCA'), true)
  assert.equal(ventaConIva('NDB'), true)
  assert.equal(ventaConIva('PSP'), false)
  assert.equal(ventaConIva('NCP'), false)
  const [r] = posicionIva([
    fila('debito', 'PSP', 99, { total: 1000 }),
    fila('debito', 'NCP', 9, { total: 100 }),
    fila('debito', 'FCA', 21),
  ])
  assert.equal(r.debito.iva, 21)
  assert.deepEqual(r.sinFactura, { cantidad: 2, total: 900 })
})

test('ventas de Fudo agrupadas por día: cuentan sus comprobantes; las facturas C van aparte', () => {
  const [r] = posicionIva([
    fila('debito', 'FCB', 630, { total: 3630, cantidad: 2 }),
    fila('debito', 'NCB', 21, { total: 121, cantidad: 1 }),
    fila('debito', 'FCC', 0, { total: 5000, cantidad: 7 }),
    fila('debito', 'PSP', 0, { total: 100 }),
  ])
  assert.equal(r.debito.iva, 609)
  assert.deepEqual(r.facturasC, { cantidad: 7, total: 5000 })
  assert.deepEqual(r.sinFactura, { cantidad: 1, total: 100 })
  // El título del detalle cuenta comprobantes, no renglones (2 + 1, no 2 filas).
  assert.equal(r.debito.comprobantes.length, 2)
  assert.equal(contarComprobantes(r.debito.comprobantes), 3)
})

test('una NC con importes en negativo resta igual (se toma el valor absoluto)', () => {
  const [r] = posicionIva([fila('debito', 'FCA', 100), fila('debito', 'NCA', -40)])
  assert.equal(r.debito.iva, 60)
})

test('por razón social, y las unidades sin asignar al final', () => {
  const rs = posicionIva([
    fila('debito', 'FCA', 10, { razonSocialId: null }),
    fila('credito', 'A', 5, { razonSocialId: 'rs2', razonSocial: 'Alfa SA' }),
    fila('credito', 'A', 7, { razonSocialId: 'rs1', razonSocial: 'Beta SRL' }),
  ])
  assert.deepEqual(rs.map(r => [r.nombre, r.diferencia]), [['Alfa SA', -5], ['Beta SRL', -7], ['Sin razón social asignada', 10]])
})
