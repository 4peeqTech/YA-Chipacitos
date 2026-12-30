// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { avisoDeFudo } from './avisoFudo.ts'

const local = (r = {}) => ({ local: 'X', ok: true, resumen: { nuevos: 0, cambiados: 0, pagos: 0, anulados: 0, en_espera: 0, ...r } })

test('sin cambios ni espera: todo al día y no se rearma', () => {
  assert.deepEqual(avisoDeFudo([local(), local()], 0), { texto: 'Fudo: todo al día', rearmar: false })
  assert.deepEqual(avisoDeFudo([], 0), { texto: 'Fudo: todo al día', rearmar: false })
})

test('cambios traídos: igual que antes', () => {
  assert.deepEqual(avisoDeFudo([local({ nuevos: 1 })], 0), { texto: 'Fudo: 1 cambio traído', rearmar: true })
  assert.deepEqual(avisoDeFudo([local({ cambiados: 2 }), local({ pagos: 3, anulados: 1 })]), { texto: 'Fudo: 6 cambios traídos', rearmar: true })
})

test('en espera por un mes cerrado: nunca dice «todo al día»', () => {
  assert.deepEqual(avisoDeFudo([local(), local({ en_espera: 2 })], 0), { texto: 'Fudo: 2 en espera por un mes cerrado', rearmar: true })
  assert.equal(avisoDeFudo([local({ cambiados: 1, en_espera: 2 })], 0).texto, 'Fudo: 1 cambio traído · 2 en espera por un mes cerrado')
})

test('lo que ya se ve en la página no la vuelve a armar', () => {
  assert.equal(avisoDeFudo([local({ en_espera: 2 })], 2).rearmar, false)
  assert.equal(avisoDeFudo([local({ en_espera: 3 })], 2).rearmar, true)
  assert.equal(avisoDeFudo([local({ en_espera: 2 })]).rearmar, false) // Agenda: no muestra lo que espera
})

test('las omitidas y las que fallaron no cuentan', () => {
  assert.deepEqual(avisoDeFudo([{ ...local({ nuevos: 5, en_espera: 5 }), omitido: true }, { local: 'Y', ok: false, error: 'x' }], 0), { texto: 'Fudo: todo al día', rearmar: false })
})
