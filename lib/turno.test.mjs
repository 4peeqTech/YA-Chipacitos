import test from 'node:test'
import assert from 'node:assert/strict'
import { crearTurno, SinTiempo } from './turno.ts'

const espera = ms => new Promise(r => setTimeout(r, ms))

test('las tareas van de a una y en el orden en que llegaron', async () => {
  const turno = crearTurno(5_000)
  let corriendo = 0, maximo = 0
  const orden = []
  const tarea = (n, ms) => turno(async () => {
    maximo = Math.max(maximo, ++corriendo)
    await espera(ms)
    orden.push(n)
    corriendo--
    return n * 10
  })
  assert.deepEqual(await Promise.all([tarea(1, 15), tarea(2, 1), tarea(3, 5)]), [10, 20, 30])
  assert.equal(maximo, 1)
  assert.deepEqual(orden, [1, 2, 3])
})

test('si una falla, falla solo esa y las demás siguen', async () => {
  const turno = crearTurno(5_000)
  const r = await Promise.allSettled([
    turno(async () => 'a'),
    turno(async () => { throw new Error('tardó demasiado') }),
    turno(async () => 'c'),
  ])
  assert.deepEqual(r.map(x => x.status), ['fulfilled', 'rejected', 'fulfilled'])
  assert.equal(r[2].value, 'c')
})

test('la que recibe su turno pasado el límite no arranca', async () => {
  const turno = crearTurno(20)
  let arranco = false
  const r = await Promise.allSettled([
    turno(async () => { await espera(50); return 'a' }),
    turno(async () => { arranco = true }),
  ])
  assert.equal(r[0].value, 'a')
  assert.ok(r[1].reason instanceof SinTiempo)
  assert.equal(arranco, false)
})
