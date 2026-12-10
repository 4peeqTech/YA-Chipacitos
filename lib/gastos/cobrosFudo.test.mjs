// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { cobrosPorDia, rangoImportacion } from './cobrosFudo.ts'

const m = (fecha, medio, monto, extra = {}) => ({ fecha, medio, monto, origen: 'venta', cancelado: false, ...extra })

test('cobrosPorDia: suma por día de Argentina y medio; sin anulados ni pagos de gastos', () => {
  const filas = cobrosPorDia([
    m('2026-12-09T03:10:00Z', 'Efectivo', 1000),          // 00:10 del 9 en Argentina
    m('2026-12-09T02:50:00Z', 'Efectivo', 500),           // 23:50 del 8 en Argentina
    m('2026-12-09T15:00:00Z', 'Efectivo', 250.5),
    m('2026-12-09T15:00:00Z', 'Mercado Pago', 300),
    m('2026-12-09T16:00:00Z', 'Efectivo', 999, { cancelado: true }),
    m('2026-12-09T16:00:00Z', 'Efectivo', 777, { origen: 'gasto' }),
  ])
  assert.deepEqual(filas, [
    { fecha: '2026-12-08', caja_fudo: '', medio: 'Efectivo', importe: 500 },
    { fecha: '2026-12-09', caja_fudo: '', medio: 'Efectivo', importe: 1250.5 },
    { fecha: '2026-12-09', caja_fudo: '', medio: 'Mercado Pago', importe: 300 },
  ])
})

test('cobrosPorDia: un instante sin fecha válida no entra', () => {
  assert.deepEqual(cobrosPorDia([m('', 'Efectivo', 10)]), [])
})

test('rangoImportacion: los últimos 7 días, o desde la última importación buena si fue antes (hasta 62 días)', () => {
  assert.deepEqual(rangoImportacion('2026-12-10', null), { desde: '2026-12-04', hasta: '2026-12-10' })
  assert.deepEqual(rangoImportacion('2026-12-10', '2026-12-09'), { desde: '2026-12-04', hasta: '2026-12-10' })
  assert.deepEqual(rangoImportacion('2026-12-10', '2026-11-20'), { desde: '2026-11-21', hasta: '2026-12-10' })
  assert.deepEqual(rangoImportacion('2026-12-10', '2026-01-01'), { desde: '2026-10-10', hasta: '2026-12-10' })
})
