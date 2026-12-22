// Quién recibe los totales del Resumen sin tener Tesorería (T12, provisorio). Correr: npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { recibeTotalesDelResumen } from './resumenAcceso.ts'

const a = (rol, o = {}) => ({ rol, permisos: ['pantalla:resumen'], ...o })

test('Gerencia Directiva recibe los totales', () => {
  assert.equal(recibeTotalesDelResumen(a('gerencia_directiva')), true)
})
test('el coordinador operativo y los demás roles, no: sigue mandando la base', () => {
  for (const rol of ['coordinador_operativo_y_compras', 'gerencia_operativa', 'rrhh', 'admin', '']) assert.equal(recibeTotalesDelResumen(a(rol)), false)
})
test('sin la pantalla del Resumen, tampoco', () => {
  assert.equal(recibeTotalesDelResumen(a('gerencia_directiva', { permisos: [] })), false)
  assert.equal(recibeTotalesDelResumen(null), false)
})
test('mirando como otra persona no se le amplía nada a quien mira', () => {
  assert.equal(recibeTotalesDelResumen(a('gerencia_directiva', { quienMira: { id: 'x', nombre: 'Y' } })), false)
})
