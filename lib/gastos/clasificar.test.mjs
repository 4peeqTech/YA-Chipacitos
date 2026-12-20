// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { soloClasifica } from './clasificar.ts'

const base = { cuenta: '', monto: 15000, fecha: '2026-12-19', local: 'YA! GOYA', periodo: '', formaPago: 'Efectivo' }

test('ponerle la cuenta por primera vez es solo clasificar', () => {
  assert.equal(soloClasifica(base, { ...base, cuenta: '5.1.02.05' }), true)
})

test('si ya tenía cuenta, o se cambia la plata o el mes, no', () => {
  assert.equal(soloClasifica({ ...base, cuenta: '5.1.02.04' }, { ...base, cuenta: '5.1.02.05' }), false)
  assert.equal(soloClasifica(base, base), false) // sin cuenta nueva
  assert.equal(soloClasifica(base, { ...base, cuenta: '5.1.02.05', monto: 16000 }), false)
  assert.equal(soloClasifica(base, { ...base, cuenta: '5.1.02.05', fecha: '2026-12-18' }), false)
  assert.equal(soloClasifica(base, { ...base, cuenta: '5.1.02.05', local: 'YA! ITUZAINGO' }), false)
  assert.equal(soloClasifica(base, { ...base, cuenta: '5.1.02.05', periodo: '2026-11' }), false)
  assert.equal(soloClasifica(base, { ...base, cuenta: '5.1.02.05', formaPago: 'Transferencia' }), false)
})
