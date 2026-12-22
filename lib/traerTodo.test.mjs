import test from 'node:test'
import assert from 'node:assert/strict'
import { traerTodo } from './traerTodo.ts'

const base = n => Array.from({ length: n }, (_, i) => i)
const de = (filas, falla) => {
  const pedidos = []
  const pedir = async (desde, hasta) => {
    pedidos.push([desde, hasta])
    if (falla === pedidos.length) return { data: null, error: { message: 'se cortó' } }
    return { data: filas.slice(desde, hasta + 1), error: null }
  }
  return { pedir, pedidos }
}

test('traerTodo: junta todas las páginas, sin repetir ni saltear', async () => {
  const { pedir, pedidos } = de(base(2500))
  assert.deepEqual(await traerTodo(pedir), { data: base(2500), error: null })
  assert.deepEqual(pedidos, [[0, 999], [1000, 1999], [2000, 2999]])
})

test('traerTodo: con 1000 justas pide una más y termina; sin filas, lista vacía', async () => {
  const mil = de(base(1000))
  assert.equal((await traerTodo(mil.pedir)).data.length, 1000)
  assert.equal(mil.pedidos.length, 2)
  assert.deepEqual(await traerTodo(de([]).pedir), { data: [], error: null })
})

test('traerTodo: si falla la primera página, devuelve el error', async () => {
  assert.deepEqual(await traerTodo(de(base(10), 1).pedir), { data: null, error: { message: 'se cortó' } })
})

test('traerTodo: si falla a mitad de camino no devuelve lo parcial (QA 22-12)', async () => {
  assert.deepEqual(await traerTodo(de(base(2500), 2).pedir), { data: null, error: { message: 'se cortó' } })
})
