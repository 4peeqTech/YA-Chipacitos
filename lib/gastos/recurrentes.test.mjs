import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mesDelPrimerGasto, textoVence, venceDelPeriodo } from './recurrentes.ts'

test('el vencimiento cae en el mes del gasto o en el siguiente', () => {
  assert.equal(venceDelPeriodo('2026-12', 28, false), '2026-12-28')
  assert.equal(venceDelPeriodo('2026-11', 5, true), '2026-12-05')
  assert.equal(venceDelPeriodo('2026-12', 5, true), '2027-01-05')
})

test('en un mes más corto vence el último día', () => {
  assert.equal(venceDelPeriodo('2027-02', 31, false), '2027-02-28')
  assert.equal(venceDelPeriodo('2027-01', 30, true), '2027-02-28')
  assert.equal(venceDelPeriodo('2028-02', 30, false), '2028-02-29')
  assert.equal(venceDelPeriodo('2027-04', 31, false), '2027-04-30')
})

test('el primer gasto de una plantilla nueva es el del mes de «Desde», aunque ya haya empezado', () => {
  assert.equal(mesDelPrimerGasto('2026-12-28', '2026-12-28', true), '2026-12')
  assert.equal(mesDelPrimerGasto('2026-10-15', '2026-12-28', true), '2026-10')
  assert.equal(mesDelPrimerGasto('2027-03-01', '2026-12-28', true), '2027-03')
})

test('al editar, el cambio vale desde el mes que viene: el de este mes ya está creado', () => {
  assert.equal(mesDelPrimerGasto('2026-10-15', '2026-12-28', false), '2027-01')
  assert.equal(mesDelPrimerGasto('2027-03-01', '2026-12-28', false), '2027-03')
})

test('cómo se lee en la lista', () => {
  assert.equal(textoVence(5, false), 'vence el 5')
  assert.equal(textoVence(5, true), 'vence el 5 del mes siguiente')
  assert.equal(textoVence(31, false), 'vence el último día del mes')
  assert.equal(textoVence(31, true), 'vence el último día del mes siguiente')
  assert.equal(textoVence(null, null), '—')
})
