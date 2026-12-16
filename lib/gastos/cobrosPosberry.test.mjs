// npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { cobrosPosberryPorDia, diaArgentina, limitesUtc, medioPosberry } from './cobrosPosberry.ts'

let n = 0
const v = (fdocumento, rtotbruto, extra = {}) => ({
  id: `v${++n}`, fdocumento, rtotbruto, idtipodoc: extra.tipo ?? 'FCB', scondpago: extra.pago ?? 'EFE',
  banulado: extra.anulada ? 'T' : 'F', deletedon: extra.borrada ? '2026-11-20T10:00:00Z' : null,
})

test('una venta de las 22 h de Argentina queda en su día (Posberry guarda UTC)', () => {
  assert.equal(diaArgentina('2026-11-16T01:30:00.000Z'), '2026-11-15')
  assert.equal(diaArgentina('2026-11-16T03:00:00.000Z'), '2026-11-16')
  assert.equal(diaArgentina(null), null)
})

test('los límites UTC cubren los días de Argentina enteros', () => {
  assert.deepEqual(limitesUtc('2026-11-01', '2026-11-30'), { gte: '2026-11-01T03:00:00.000Z', lt: '2026-12-01T03:00:00.000Z' })
  assert.deepEqual(limitesUtc('2026-12-31', '2026-12-31'), { gte: '2026-12-31T03:00:00.000Z', lt: '2027-01-01T03:00:00.000Z' })
})

test('suma por día y medio; efectivo con nombre, el resto con su código', () => {
  const filas = cobrosPosberryPorDia([
    v('2026-11-15T13:00:00Z', 1000), v('2026-11-15T14:00:00Z', 500.5), v('2026-11-15T15:00:00Z', 700, { pago: 'T01' }),
    v('2026-11-16T01:00:00Z', 300), // 22 h del 15
    v('2026-11-16T12:00:00Z', 200, { tipo: 'PSP' }),
  ], '2026-11-01', '2026-11-30')
  assert.deepEqual(filas, [
    { fecha: '2026-11-15', caja_fudo: 'Posberry', medio: 'Efectivo', importe: 1800.5 },
    { fecha: '2026-11-15', caja_fudo: 'Posberry', medio: 'Posberry T01', importe: 700 },
    { fecha: '2026-11-16', caja_fudo: 'Posberry', medio: 'Efectivo', importe: 200 },
  ])
})

test('anuladas y borradas no cuentan; una nota de crédito resta', () => {
  const filas = cobrosPosberryPorDia([
    v('2026-11-15T13:00:00Z', 1000), v('2026-11-15T13:10:00Z', 999, { anulada: true }), v('2026-11-15T13:20:00Z', 888, { borrada: true }),
    v('2026-11-15T13:30:00Z', 250, { tipo: 'NCB' }),
  ], '2026-11-15', '2026-11-15')
  assert.deepEqual(filas.map(f => f.importe), [750])
})

test('fuera del rango no entra', () => {
  assert.equal(cobrosPosberryPorDia([v('2026-10-31T20:00:00Z', 100), v('2026-12-01T04:00:00Z', 100)], '2026-11-01', '2026-11-30').length, 0)
})

test('medio vacío o desconocido', () => {
  assert.equal(medioPosberry(null), 'Sin medio')
  assert.equal(medioPosberry(' efe '), 'Efectivo')
  assert.equal(medioPosberry('T52'), 'Posberry T52')
})
