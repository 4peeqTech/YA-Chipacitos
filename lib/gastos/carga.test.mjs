// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  ajustarAlMonto, faltaParaCreditoFiscal, ivaDe, normalizarComprobante, partir, periodoDe, repartoParaGuardar, sumaDesglose,
  validarReparto, validarVencimientos, vencimientosPorPlazo, vencimientosSegunComprobante, DESGLOSE_VACIO,
} from './carga.ts'

test('normalizarComprobante: misma regla que _comprobante_normalizar', () => {
  assert.equal(normalizarComprobante('1-123'), '0001-00000123')
  assert.equal(normalizarComprobante('00002 00000045'), '00002-00000045')
  assert.equal(normalizarComprobante('000100000123'), '0001-00000123')
  assert.equal(normalizarComprobante('#123'), '123')
  assert.equal(normalizarComprobante('  '), null)
})

test('desglose de una Factura A de $121.000', () => {
  assert.equal(ivaDe(100000, 21), 21000)
  assert.equal(ivaDe(1234.56, 10.5), 129.63)
  assert.equal(sumaDesglose({ ...DESGLOSE_VACIO, neto: 100000, iva21: 21000 }), 121000)
  assert.equal(sumaDesglose({ ...DESGLOSE_VACIO, neto: 0.1, iva21: 0.2 }), 0.3)
})

test('partir: los centavos van a la última parte', () => {
  assert.deepEqual(partir(121000, 3), [40333.33, 40333.33, 40333.34])
  assert.deepEqual(partir(100, 1), [100])
  assert.deepEqual(partir(100, 0), [])
})

test('vencimientos del plazo del proveedor', () => {
  assert.deepEqual(vencimientosPorPlazo('2026-11-10', 121000, null, [30, 60, 90]), [
    { fecha: '2026-12-10', importe: 40333.33 }, { fecha: '2027-01-09', importe: 40333.33 }, { fecha: '2027-02-08', importe: 40333.34 },
  ])
  assert.deepEqual(vencimientosPorPlazo('2026-11-10', 500, 15, null), [{ fecha: '2026-11-25', importe: 500 }])
  assert.deepEqual(vencimientosPorPlazo('2026-11-10', 500, 15, null, '2026-11-12'), [{ fecha: '2026-11-12', importe: 500 }])
  assert.deepEqual(vencimientosPorPlazo('2026-11-10', 500, null, null), [{ fecha: '', importe: 500 }])
})

test('ajustarAlMonto: uno sigue al monto, varios se vuelven a partir', () => {
  assert.deepEqual(ajustarAlMonto([{ fecha: '2026-12-01', importe: 10 }], 99), [{ fecha: '2026-12-01', importe: 99 }])
  assert.deepEqual(ajustarAlMonto([{ fecha: 'a', importe: 1 }, { fecha: 'b', importe: 1 }], 100.01), [{ fecha: 'a', importe: 50.01 }, { fecha: 'b', importe: 50 }])
})

test('validarVencimientos', () => {
  assert.equal(validarVencimientos([{ fecha: '', importe: 100 }], 100), null)
  assert.match(validarVencimientos([{ fecha: '2026-12-01', importe: 50 }, { fecha: '2026-12-15', importe: 40 }], 100), /suman 90.00/)
  assert.match(validarVencimientos([{ fecha: '', importe: 50 }, { fecha: '2026-12-15', importe: 50 }], 100), /cada uno lleva su fecha/)
})

test('reparto 60/40 y validaciones', () => {
  const l = [{ unidad: 'YA! PARAGUAY', valor: 60 }, { unidad: 'YA! CORDOBA', valor: 40 }]
  assert.equal(validarReparto(l, 'porcentaje', 100000), null)
  assert.match(validarReparto([{ unidad: 'YA! PARAGUAY', valor: 60 }, { unidad: 'YA! CORDOBA', valor: 30 }], 'porcentaje', 100000), /suma 90 %/)
  assert.match(validarReparto([{ unidad: 'YA! PARAGUAY', valor: 1 }, { unidad: 'YA! PARAGUAY', valor: 99 }], 'porcentaje', 1), /dos veces/)
  assert.match(validarReparto([{ unidad: 'YA! PARAGUAY', valor: 60000 }], 'importe', 100000), /suma 60000.00/)
  assert.deepEqual(repartoParaGuardar(true, l, 'porcentaje')[0], { unidad: 'YA! PARAGUAY', porcentaje: 60, importe: null })
  assert.deepEqual(repartoParaGuardar(false, l, 'porcentaje'), [])
})

test('periodoDe', () => {
  assert.equal(periodoDe('2026-10-31'), '2026-10')
  assert.equal(periodoDe(''), '')
})

test('vencimientosSegunComprobante: una NC no toma los plazos del proveedor', () => {
  assert.deepEqual(vencimientosSegunComprobante('NC', '2026-12-10', 12100, null, [30, 60, 90]), [{ fecha: '2026-12-10', importe: 12100 }])
  assert.deepEqual(vencimientosSegunComprobante('NC', '2026-12-10', 12100, 30, null), [{ fecha: '2026-12-10', importe: 12100 }])
  // Una factura del mismo proveedor sigue en cuotas.
  assert.equal(vencimientosSegunComprobante('A', '2026-12-10', 121000, null, [30, 60, 90]).length, 3)
})

test('crédito fiscal: Factura A (o su NC) con neto e IVA; si no, dice qué falta', () => {
  const lleno = { neto: 100000, iva21: 21000, iva105: null, iva27: null }
  assert.equal(faltaParaCreditoFiscal('A', lleno), null)
  assert.equal(faltaParaCreditoFiscal('NC', lleno), null)
  assert.equal(faltaParaCreditoFiscal('A', { neto: 100000, iva21: null, iva105: 10500, iva27: null }), null)
  assert.equal(faltaParaCreditoFiscal('B', lleno)?.campo, 'comprobante')
  assert.equal(faltaParaCreditoFiscal('ticket', lleno)?.campo, 'comprobante')
  assert.equal(faltaParaCreditoFiscal(null, lleno)?.campo, 'comprobante')
  assert.equal(faltaParaCreditoFiscal('A', { neto: null, iva21: null, iva105: null, iva27: null })?.campo, 'desglose')
  assert.equal(faltaParaCreditoFiscal('A', { neto: 100000, iva21: null, iva105: null, iva27: null })?.campo, 'desglose')
  assert.equal(faltaParaCreditoFiscal('A', { neto: 0, iva21: 21000, iva105: null, iva27: null })?.campo, 'desglose')
})
