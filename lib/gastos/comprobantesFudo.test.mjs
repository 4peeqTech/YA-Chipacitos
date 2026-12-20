// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { comprobanteDeFudo } from './comprobantesFudo.ts'

// Como viene de /commercial-documents (sin datos del comprador).
const factura = {
  id: '1448',
  attributes: {
    code: 'invoice', isEmitted: true, status: 'ACCEPTED', createdAt: '2026-12-20T15:19:36Z',
    subtotal: 8512.4, taxAmount: 1787.6, grandTotal: 10300,
    printData: { date: '2026-12-20', pointOfSale: 13, billType: 'factura_b', typeCode: 6, number: 1442,
      total: 10300, netTotal: 8512.396694, ivaAmount: 1787.603306, cae: '76512345678901' },
  },
}

test('una factura B emitida', () => {
  assert.deepEqual(comprobanteDeFudo(factura), {
    fudo_id: '1448', fecha: '2026-12-20', tipo: 'FCB', punto_venta: 13, numero: '0013-00001442',
    neto: 8512.4, iva: 1787.6, total: 10300, cae: '76512345678901',
  })
})

test('nota de crédito y factura A por código AFIP; sin código, por billType', () => {
  const nc = { ...factura, attributes: { ...factura.attributes, printData: { ...factura.attributes.printData, typeCode: 8 } } }
  assert.equal(comprobanteDeFudo(nc)?.tipo, 'NCB')
  const a = { ...factura, attributes: { ...factura.attributes, printData: { ...factura.attributes.printData, typeCode: 1 } } }
  assert.equal(comprobanteDeFudo(a)?.tipo, 'FCA')
  const sinCodigo = { ...factura, attributes: { ...factura.attributes, printData: { ...factura.attributes.printData, typeCode: undefined, billType: 'nota_de_credito_a' } } }
  assert.equal(comprobanteDeFudo(sinCodigo)?.tipo, 'NCA')
})

test('no emitida, rechazada o de tipo desconocido: no se guarda', () => {
  assert.equal(comprobanteDeFudo({ ...factura, attributes: { ...factura.attributes, isEmitted: false } }), null)
  assert.equal(comprobanteDeFudo({ ...factura, attributes: { ...factura.attributes, status: 'REJECTED' } }), null)
  assert.equal(comprobanteDeFudo({ ...factura, attributes: { ...factura.attributes, printData: { billType: 'remito' } } }), null)
})

test('sin fecha de impresión usa la de creación en hora de Argentina', () => {
  const tarde = { ...factura, attributes: { ...factura.attributes, createdAt: '2026-12-21T02:30:00Z', printData: { ...factura.attributes.printData, date: undefined } } }
  assert.equal(comprobanteDeFudo(tarde)?.fecha, '2026-12-20')
})
