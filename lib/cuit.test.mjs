// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { cuitValido, formatearCuit, soloDigitos } from './cuit.ts'

test('cuitValido: misma regla que _cuit_valido de la base', () => {
  assert.equal(cuitValido('33-71770212-9'), true)
  assert.equal(cuitValido('33717702129'), true)
  assert.equal(cuitValido('20-99999990-6'), true)
  assert.equal(cuitValido('33-71770212-8'), false)
  assert.equal(cuitValido('30-99999991-0'), false) // verificador 10: no existe
  assert.equal(cuitValido('2099'), false)
  assert.equal(cuitValido(''), false)
  assert.equal(cuitValido(null), false)
})

test('formatearCuit y soloDigitos', () => {
  assert.equal(formatearCuit('20999999906'), '20-99999990-6')
  assert.equal(formatearCuit(' 20 99999990 6 '), '20-99999990-6')
  assert.equal(formatearCuit('123'), '123')
  assert.equal(soloDigitos('20-99999990-6'), '20999999906')
})
