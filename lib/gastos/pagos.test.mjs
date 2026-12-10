// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { mismoProveedor, mismoProveedorPorGasto, repartir, totalAPagar } from './pagos.ts'

const f = (id, saldo, vence, extra = {}) => ({ gastoId: id, esNc: false, saldo, vence, fecha: vence, ...extra })
const nc = (id, saldo) => ({ gastoId: id, esNc: true, saldo, vence: '2026-12-01', fecha: '2026-12-01' })

test('repartir: de lo que vence antes a lo que vence después (misma regla que pagos_registrar)', () => {
  const r = repartir([f('b', 40000, '2026-12-20'), f('a', 40000, '2026-12-10')], 50000, 0)
  assert.deepEqual(r.aplicaciones.map(a => [a.gastoId, a.monto, a.queda]), [['a', 40000, 0], ['b', 10000, 30000]])
  assert.equal(r.sobra, 0)
})

test('repartir: la NC se aplica entera primero y baja lo que hay que pagar', () => {
  const items = [f('fac', 30000, '2026-12-03'), nc('nc', 5000)]
  assert.equal(totalAPagar(items), 25000)
  const r = repartir(items, 25000, 0)
  assert.deepEqual(r.aplicaciones.map(a => [a.gastoId, a.monto]), [['nc', -5000], ['fac', 30000]])
  assert.equal(r.sobra, 0)
})

test('repartir: el saldo a favor suma a lo disponible', () => {
  const r = repartir([f('a', 10000, '2026-12-10')], 3000, 7000)
  assert.deepEqual(r.aplicaciones.map(a => [a.gastoId, a.monto, a.queda]), [['a', 10000, 0]])
})

test('repartir: lo que sobra se informa (la base lo rechaza fuera de los cheques de terceros)', () => {
  const r = repartir([f('a', 10000, '2026-12-10')], 12000, 0)
  assert.equal(r.sobra, 2000)
})

test('repartir: a un gasto que no le llega se le aplica 0 (no entra en el pago)', () => {
  const r = repartir([f('a', 10000, '2026-12-10'), f('b', 5000, '2026-12-11')], 10000, 0)
  assert.deepEqual(r.aplicaciones.map(a => [a.gastoId, a.monto]), [['a', 10000], ['b', 0]])
})

test('repartir: redondea a centavos', () => {
  const r = repartir([f('a', 0.1, '2026-12-10'), f('b', 0.2, '2026-12-11')], 0.3, 0)
  assert.deepEqual(r.aplicaciones.map(a => a.monto), [0.1, 0.2])
  assert.equal(r.sobra, 0)
})

test('mismoProveedor: un pago es de un solo proveedor; sin proveedor, de un solo gasto', () => {
  assert.equal(mismoProveedor([{ proveedorId: 'p1' }, { proveedorId: 'p1' }]), true)
  assert.equal(mismoProveedor([{ proveedorId: 'p1' }, { proveedorId: 'p2' }]), false)
  assert.equal(mismoProveedor([{ proveedorId: null }]), true)
  assert.equal(mismoProveedor([{ proveedorId: null }, { proveedorId: null }]), false)
  assert.equal(mismoProveedor([]), false)
})

test('mismoProveedorPorGasto: dos cuotas del mismo gasto sin proveedor se pagan juntas', () => {
  assert.equal(mismoProveedorPorGasto([{ gastoId: 'g', proveedorId: null }, { gastoId: 'g', proveedorId: null }]), true)
  assert.equal(mismoProveedorPorGasto([{ gastoId: 'g', proveedorId: null }, { gastoId: 'h', proveedorId: null }]), false)
  assert.equal(mismoProveedorPorGasto([{ gastoId: 'g', proveedorId: 'p' }, { gastoId: 'h', proveedorId: 'p' }]), true)
})
