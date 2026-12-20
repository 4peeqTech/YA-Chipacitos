// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { ETIQUETA_USO, usoGastosDe } from './plan.ts'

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
