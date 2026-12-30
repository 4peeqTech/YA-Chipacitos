// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { ETIQUETA_USO, cuentasParaElegir, usoGastosDe } from './plan.ts'

test('usoGastosDe reconoce los tres usos y descarta lo demás', () => {
  assert.equal(usoGastosDe('gasto'), 'gasto')
  assert.equal(usoGastosDe('otro_pago'), 'otro_pago')
  // Etapa 0 (18-12): las compras de los locales a la fábrica.
  assert.equal(usoGastosDe('compra_interna'), 'compra_interna')
  // 20-12: comprobantes solo para el crédito fiscal.
  assert.equal(usoGastosDe('solo_iva'), 'solo_iva')
  assert.equal(usoGastosDe(null), null)
  assert.equal(usoGastosDe(undefined), null)
  assert.equal(usoGastosDe('cualquiera'), null)
})

test('cada uso tiene su etiqueta', () => {
  for (const uso of ['gasto', 'otro_pago', 'compra_interna', 'solo_iva']) assert.ok(ETIQUETA_USO[uso])
})

test('una cuenta apagada no se ofrece, salvo que ya estuviera elegida', () => {
  const cuentas = [{ codigo: 'a', activa: true }, { codigo: 'b', activa: false }, { codigo: 'c', activa: false }]
  const codigos = (...elegidas) => cuentasParaElegir(cuentas, ...elegidas).map(c => c.codigo)
  assert.deepEqual(codigos(), ['a'])
  assert.deepEqual(codigos('', null, undefined), ['a'])
  assert.deepEqual(codigos('b'), ['a', 'b'])
  assert.deepEqual(codigos('a', 'c'), ['a', 'c'])
})
