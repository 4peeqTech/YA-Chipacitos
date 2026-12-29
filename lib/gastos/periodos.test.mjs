// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { avisoMesCerrado, mesPropuesto, mesesEstanCerrados, mesQueSigue, mesesParaElegir, nombrePeriodo, periodoDe } from './periodos.ts'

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

test('mesesEstanCerrados: nombra los que hay que reabrir; sin saber cuáles, no inventa uno', () => {
  assert.equal(mesesEstanCerrados(['2026-10']), 'octubre 2026 está cerrado')
  assert.equal(mesesEstanCerrados(['2026-10', '2026-11']), 'octubre 2026 y noviembre 2026 están cerrados')
  assert.equal(mesesEstanCerrados(['2026-09', '2026-10', '2026-11']), 'septiembre 2026, octubre 2026 y noviembre 2026 están cerrados')
  assert.equal(mesesEstanCerrados(null), 'toca un mes que está cerrado')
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

test('mesQueSigue: el primero abierto después del último cerrado; sin cerrados, el anterior al actual', () => {
  const m = (...e) => e.map(([periodo, estado]) => ({ periodo, estado }))
  assert.equal(mesQueSigue(m(['2026-12', 'abierto'], ['2026-11', 'abierto'], ['2026-10', 'abierto']), '2026-12'), '2026-11')
  assert.equal(mesQueSigue(m(['2026-12', 'abierto'], ['2026-11', 'abierto'], ['2026-10', 'cerrado'], ['2026-09', 'abierto']), '2026-12'), '2026-11')
  assert.equal(mesQueSigue(m(['2026-12', 'cerrado'], ['2026-11', 'cerrado']), '2026-12'), null)
  // Reabierto en el medio: va primero el que se reabrió.
  const conReabierto = m(['2026-12', 'abierto'], ['2026-11', 'cerrado'], ['2026-10', 'abierto'], ['2026-09', 'cerrado'])
  conReabierto[2].reabierto_en = '2026-12-10T12:00:00Z'
  assert.equal(mesQueSigue(conReabierto, '2026-12'), '2026-10')
  // Uno que nunca se cerró antes del último cerrado no cuenta como reabierto; el actual tampoco va.
  assert.equal(mesQueSigue(m(['2026-12', 'abierto'], ['2026-11', 'cerrado'], ['2026-10', 'abierto']), '2026-12'), null)
  assert.equal(mesQueSigue(m(['2026-12', 'abierto'], ['2026-11', 'abierto'], ['2026-10', 'cerrado']), '2026-12'), '2026-11')
  assert.equal(mesQueSigue(m(['2026-12', 'abierto']), '2026-12'), null)
})
