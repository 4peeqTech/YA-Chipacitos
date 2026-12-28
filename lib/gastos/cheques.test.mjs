// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { chequesPorCuota, agruparPropios, resumenTerceros, totalCheques, validarChequesPropios } from './cheques.ts'

const ch = (numero, importe, fechaCobro = '2026-12-20') => ({ numero, importe, fechaCobro })

test('totalCheques: suma a centavos; los vacíos no suman', () => {
  assert.equal(totalCheques([ch('1', 0.1), ch('2', 0.2), ch('3', null)]), 0.3)
})

test('validarChequesPropios: las mismas reglas que pagos_registrar', () => {
  assert.equal(validarChequesPropios([], '2026-12-03'), 'Cargá los cheques que entregás.')
  assert.equal(validarChequesPropios([ch(' ', 100)], '2026-12-03'), 'Poné el número de cada cheque.')
  assert.equal(validarChequesPropios([ch('1', 0)], '2026-12-03'), 'El importe del cheque N° 1 tiene que ser mayor que cero.')
  assert.equal(validarChequesPropios([ch('1', 10, '')], '2026-12-03'), 'Poné la fecha de cobro del cheque N° 1.')
  assert.equal(validarChequesPropios([ch('1', 10, '2026-12-02')], '2026-12-03'), 'La fecha de cobro del cheque N° 1 no puede ser anterior al pago.')
  assert.equal(validarChequesPropios([ch('1', 10), ch(' 1', 5)], '2026-12-03'), 'El cheque N° 1 está dos veces.')
  assert.equal(validarChequesPropios([ch('1', 10), ch('2', 5, '2026-12-03')], '2026-12-03'), null)
})

test('resumenTerceros: el sobrante queda a favor; si no alcanza, lo que falta queda pendiente', () => {
  assert.deepEqual(resumenTerceros([100000], 80000), { elegido: 100000, aFavor: 20000, falta: 0 })
  assert.deepEqual(resumenTerceros([30000, 50000], 80000), { elegido: 80000, aFavor: 0, falta: 0 })
  assert.deepEqual(resumenTerceros([30000], 80000), { elegido: 30000, aFavor: 0, falta: 50000 })
})

test('agruparPropios: los de los próximos 7 días arriba (con los vencidos), después por día; totales por día y por cuenta', () => {
  const lista = [
    { id: 'a', fecha_cobro: '2026-12-25', importe: 100, cuenta_nombre: 'Galicia' },
    { id: 'b', fecha_cobro: '2026-12-12', importe: 50, cuenta_nombre: 'Nación' },
    { id: 'c', fecha_cobro: '2026-12-08', importe: 10, cuenta_nombre: 'Galicia' },
    { id: 'd', fecha_cobro: '2026-12-17', importe: 5, cuenta_nombre: 'Galicia' },
    { id: 'e', fecha_cobro: '2026-12-25', importe: 1, cuenta_nombre: 'Nación' },
  ]
  const g = agruparPropios(lista, '2026-12-10')
  assert.deepEqual(g.pronto.map(c => c.id), ['c', 'b', 'd'])
  assert.equal(g.totalPronto, 65)
  assert.deepEqual(g.dias.map(d => [d.fecha, d.total, d.cheques.map(c => c.id)]), [['2026-12-25', 101, ['a', 'e']]])
  assert.deepEqual(g.porCuenta, [['Galicia', 115], ['Nación', 51]])
  assert.equal(g.total, 166)
})

// R3: un cheque por cuota.
const cuotas = [{ gastoId: 'a', nro: 1, vence: '2027-01-21', saldo: 50000 }, { gastoId: 'a', nro: 2, vence: '2027-02-10', saldo: 5000 }, { gastoId: 'a', nro: 3, vence: '2027-03-25', saldo: 10913 }]
const sinCuota = cs => cs.map(({ fechaCobro, importe }) => ({ fechaCobro, importe }))

test('chequesPorCuota: cada cheque con la fecha y el importe de su cuota', () => {
  const cs = chequesPorCuota(cuotas, 65913, '2026-12-28')
  assert.deepEqual(sinCuota(cs), [
    { fechaCobro: '2027-01-21', importe: 50000 }, { fechaCobro: '2027-02-10', importe: 5000 }, { fechaCobro: '2027-03-25', importe: 10913 },
  ])
  assert.equal(totalCheques(cs), 65913)
})

test('chequesPorCuota: una cuota vencida se cobra el día del pago', () => {
  assert.deepEqual(sinCuota(chequesPorCuota([{ gastoId: 'a', nro: 1, vence: '2026-12-01', saldo: 100 }], 100, '2026-12-28')), [{ fechaCobro: '2026-12-28', importe: 100 }])
})

test('chequesPorCuota: el saldo a favor y las notas de crédito descuentan de la más vieja', () => {
  assert.deepEqual(sinCuota(chequesPorCuota(cuotas, 15000, '2026-12-28')), [{ fechaCobro: '2027-02-10', importe: 4087 }, { fechaCobro: '2027-03-25', importe: 10913 }])
  assert.deepEqual(chequesPorCuota(cuotas, 0, '2026-12-28'), [])
  assert.equal(totalCheques(chequesPorCuota([{ gastoId: 'a', nro: 1, vence: 'a', saldo: 0.1 }, { gastoId: 'a', nro: 2, vence: 'b', saldo: 0.2 }], 0.25, '')), 0.25)
})

// QA 28-12: al marcar otra cuota, el número ya escrito pasaba a un cheque de otra fecha y otro importe.
test('chequesPorCuota: cada cheque dice de qué cuota es, aunque se sumen o se descuenten otras', () => {
  const clave = cs => Object.fromEntries(cs.map(c => [c.cuota, c.fechaCobro]))
  const otra = { gastoId: 'b', nro: 1, vence: '2027-02-01', saldo: 700 }
  const antes = clave(chequesPorCuota([cuotas[0], cuotas[2]], 60913, '2026-12-28'))
  assert.deepEqual(antes, { 'a:1': '2027-01-21', 'a:3': '2027-03-25' })
  const despues = clave(chequesPorCuota([cuotas[0], otra, cuotas[1], cuotas[2]], 66613, '2026-12-28'))
  assert.equal(despues['a:3'], antes['a:3'])
  assert.deepEqual(clave(chequesPorCuota(cuotas, 15000, '2026-12-28')), { 'a:2': '2027-02-10', 'a:3': '2027-03-25' })
})
