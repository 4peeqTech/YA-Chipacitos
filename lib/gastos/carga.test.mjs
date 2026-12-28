// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import {
  ajustarAlMonto, cuotasIguales, faltaParaCreditoFiscal, faltaParaCuota, importeDePorcentaje, porcentajeDeImporte, ivaDe, normalizarComprobante, partir, periodoDe, repartoParaGuardar, sumaDesglose,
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
  assert.match(validarVencimientos([{ fecha: '2026-12-01', importe: 50 }, { fecha: '2026-12-15', importe: 40 }], 100), /suman \$ 90,00 y el gasto es de \$ 100,00/)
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

// R2 (reunión con Ceci, 23-12): partir en cuotas. La factura de $65.913 es la de la reunión.
test('faltaParaCuota: lo que falta para llegar al total, sin contar esa cuota', () => {
  const v = [{ fecha: '2027-01-21', importe: 50000 }, { fecha: '2027-02-10', importe: 5000 }, { fecha: '2027-03-25', importe: null }]
  assert.equal(faltaParaCuota(v, 2, 65913), 10913)
  // Una cuota que ya tiene importe se corrige: no se suma a sí misma.
  assert.equal(faltaParaCuota(v, 1, 65913), 15913)
  assert.equal(faltaParaCuota([{ fecha: '', importe: 0.1 }, { fecha: '', importe: 0.2 }, { fecha: '', importe: null }], 2, 1), 0.7)
})

test('faltaParaCuota: sin monto, o si las otras ya llegan al total, no hay nada para completar', () => {
  assert.equal(faltaParaCuota([{ fecha: '', importe: 10 }, { fecha: '', importe: null }], 1, null), null)
  assert.equal(faltaParaCuota([{ fecha: '', importe: 100 }, { fecha: '', importe: null }], 1, 100), null)
  assert.equal(faltaParaCuota([{ fecha: '', importe: 120 }, { fecha: '', importe: null }], 1, 100), null)
})

test('porcentaje de una cuota: ida y vuelta', () => {
  assert.equal(importeDePorcentaje(65913, 25), 16478.25)
  assert.equal(importeDePorcentaje(100, 33.33), 33.33)
  assert.equal(porcentajeDeImporte(65913, 16478.25), 25)
  assert.equal(porcentajeDeImporte(121000, 40333.34), 33.33)
  assert.equal(porcentajeDeImporte(0, 10), null)
})

test('cuotasIguales: cada tantos días desde la primera, y la última absorbe los centavos', () => {
  assert.deepEqual(cuotasIguales(100000, 3, '2027-01-21', 30), [
    { fecha: '2027-01-21', importe: 33333.33 }, { fecha: '2027-02-20', importe: 33333.33 }, { fecha: '2027-03-22', importe: 33333.34 },
  ])
  const siete = cuotasIguales(65913, 7, '2026-12-28', 7)
  assert.equal(validarVencimientos(siete, 65913), null)
  assert.equal(siete[6].fecha, '2027-02-08')
})

test('cuotasIguales: null si falta un dato o no da para una cuota de un centavo', () => {
  assert.equal(cuotasIguales(null, 3, '2027-01-21', 30), null)
  assert.equal(cuotasIguales(100, 1, '2027-01-21', 30), null)
  assert.equal(cuotasIguales(100, 25, '2027-01-21', 30), null)
  assert.equal(cuotasIguales(100, 3, '', 30), null)
  assert.equal(cuotasIguales(100, 3, '2027-01-21', 0), null)
  assert.equal(cuotasIguales(0.02, 3, '2027-01-21', 30), null)
  // Redondeando para arriba, la última quedaría en cero o negativa.
  assert.equal(cuotasIguales(0.12, 24, '2027-01-21', 30), null)
})
