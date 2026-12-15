// npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { clienteParaAplicar, ventaParaAplicar, masNuevo, filtroIncremental } from './posberryMapeo.ts'

const venta = (x = {}) => ({
  id: 'v1', idcliente: 'c1', idtipodoc: 'FCA', idpv: 8, idnumdoc: 2077, cae: '123', fdocumento: '2026-12-10T14:00:00.000Z',
  rtotneto: 82644.63, rtotimpuestos: 17355.37, rtotbruto: 100000, rtotsaldo: 100000, scondventa: 'CRE', banulado: 'F',
  fanulacion: null, idnctipodoc: null, idncnumdoc: null, updatedon: '2026-12-10T14:00:01.000Z', ...x,
})

test('ventaParaAplicar: una factura a crédito', () => {
  const v = ventaParaAplicar(venta())
  assert.equal(v.tipo, 'FCA')
  assert.equal(v.total, 100000)
  assert.equal(v.contado, false)
  assert.equal(v.anulada, false)
  assert.equal(v.nc_ref_tipo, null)
})

test('ventaParaAplicar: contado, anulada y borrada', () => {
  assert.equal(ventaParaAplicar(venta({ scondventa: 'CDO' })).contado, true)
  const a = ventaParaAplicar(venta({ banulado: 'T', fanulacion: '2026-12-11T10:00:00.000Z' }))
  assert.equal(a.anulada, true)
  assert.equal(a.anulada_en, '2026-12-11T10:00:00.000Z')
  assert.equal(ventaParaAplicar(venta({ deletedon: '2026-12-12T10:00:00.000Z' })).anulada, true)
})

test('ventaParaAplicar: una NC lleva su factura y el total en positivo', () => {
  const nc = ventaParaAplicar(venta({ idtipodoc: 'NCA', rtotbruto: -178000, idnctipodoc: 'FCA', idncnumdoc: 2077 }))
  assert.equal(nc.total, 178000)
  assert.equal(nc.nc_ref_tipo, 'FCA')
  assert.equal(nc.nc_ref_numero, 2077)
  assert.equal(ventaParaAplicar(venta({ idnctipodoc: 'FCA', idncnumdoc: 1 })).nc_ref_numero, null)
})

test('ventaParaAplicar: sin cliente o sin tipo no entra', () => {
  assert.equal(ventaParaAplicar(venta({ idcliente: null })), null)
  assert.equal(ventaParaAplicar(venta({ idtipodoc: '' })), null)
})

test('clienteParaAplicar: crédito, límite y espacios de más', () => {
  const c = clienteParaAplicar({ id: 'c1', scodcliente: '129', srazonsocial: '  GRUPO   RUPIL ', scuit: '27310766262',
    bcredito: 'T', rlimitecredito: 100000000, bactivo: 'T', updatedon: '2026-12-01T00:00:00.000Z' })
  assert.equal(c.razon_social, 'GRUPO RUPIL')
  assert.equal(c.credito, true)
  assert.equal(c.limite_credito, 100000000)
  assert.equal(c.activo, true)
  const sin = clienteParaAplicar({ id: 'c2', srazonsocial: 'X', scuit: '', bcredito: 'F', rlimitecredito: 0, bactivo: 'F' })
  assert.equal(sin.cuit, null)
  assert.equal(sin.limite_credito, null)
  assert.equal(sin.activo, false)
})

test('masNuevo: el updatedon más nuevo', () => {
  assert.equal(masNuevo(null, [{ updatedon: '2026-12-01' }, { updatedon: '2026-12-03' }, { updatedon: null }]), '2026-12-03')
  assert.equal(masNuevo('2026-12-05', [{ updatedon: '2026-12-03' }]), '2026-12-05')
})

test('ventaParaAplicar: sin fecha del comprobante usa la de modificación; sin ninguna, no entra (QA 15-12)', () => {
  assert.equal(ventaParaAplicar(venta({ fdocumento: null })).fecha_hora, '2026-12-10T14:00:01.000Z')
  assert.equal(ventaParaAplicar(venta({ fdocumento: null, updatedon: null })), null)
})

test('filtroIncremental: desde la última fecha inclusive (las filas del borde se repiten, no se pierden)', () => {
  assert.deepEqual(filtroIncremental('2026-12-10T00:00:00.000Z'), { updatedon: { gte: '2026-12-10T00:00:00.000Z' } })
})
