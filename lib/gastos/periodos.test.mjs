// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { avisoMesCerrado, mesPropuesto, mesesParaElegir, nombrePeriodo, periodoDe } from './periodos.ts'

test('nombrePeriodo y periodoDe', () => {
  assert.equal(nombrePeriodo('2026-10'), 'octubre 2026')
  assert.equal(nombrePeriodo('cualquiera'), 'cualquiera')
  assert.equal(periodoDe('2026-10-31'), '2026-10')
  assert.equal(periodoDe(null), '')
})

test('avisoMesCerrado: avisa por fecha o por período, solo si está cerrado', () => {
  assert.match(avisoMesCerrado('2026-10-15', ['2026-10']), /^Octubre 2026 está cerrado/)
  assert.match(avisoMesCerrado('2026-10', ['2026-10']), /^Octubre 2026 está cerrado/)
  assert.equal(avisoMesCerrado('2026-11-01', ['2026-10']), null)
  assert.equal(avisoMesCerrado('', ['2026-10']), null)
})

test('mesesParaElegir: el del gasto (aunque esté cerrado) y los abiertos posteriores, del más nuevo al más viejo', () => {
  const m = mesesParaElegir('2026-12-10', '2026-10', ['2026-09', '2026-10'])
  assert.deepEqual(m, [
    { periodo: '2026-12', cerrado: false },
    { periodo: '2026-11', cerrado: false },
    { periodo: '2026-10', cerrado: true },
  ])
  // Un mes de Fudo de hace más de un año se agrega igual.
  assert.ok(mesesParaElegir('2026-12-10', '2025-06', ['2025-06']).some(o => o.periodo === '2025-06' && o.cerrado))
})

test('mesPropuesto: el suyo si está abierto, si no el primero abierto después; nunca uno anterior', () => {
  assert.equal(mesPropuesto('2026-12-10', '2026-10', ['2026-10']), '2026-11')
  assert.equal(mesPropuesto('2026-12-10', '2026-10', ['2026-10', '2026-11']), '2026-12')
  assert.equal(mesPropuesto('2026-12-10', '2026-10', []), '2026-10')
  assert.equal(mesPropuesto('2026-12-10', '2026-12', ['2026-12']), '')
})
