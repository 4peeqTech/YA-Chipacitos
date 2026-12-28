// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { aPagarAgenda, alternarVencimiento, conCuotas, cuotasAPagar, cuotasCubiertas, deudoresDeAgenda, estaPartido, filasDeProveedor, mismoProveedor, mismoProveedorPorGasto, repartir, repartirPorVencimiento, totalAPagar } from './pagos.ts'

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

// «A pagar» de la agenda: una NC baja lo que hay que pagar solo si su proveedor tiene deuda, y hasta esa deuda.
const fila = (gastoId, importe, proveedorId, esNc = false) =>
  ({ gastoId, nro: 1, importe: esNc ? -importe : importe, esNc, proveedorId, proveedor: proveedorId ?? 'Sin proveedor' })

test('aPagarAgenda: la NC resta de la deuda de su proveedor', () => {
  const r = aPagarAgenda([fila('a', 100000, 'p1'), fila('b', 50000, 'p2'), fila('nc', 12100, 'p1', true)])
  assert.equal(r.total, 137900)
  assert.equal(r.descontado, 12100)
})

test('aPagarAgenda: la NC de un proveedor sin deuda no resta', () => {
  const r = aPagarAgenda([fila('a', 100000, 'p1'), fila('nc', 12100, 'p2', true)])
  assert.equal(r.total, 100000)
  assert.equal(r.descontado, 0)
})

test('aPagarAgenda: la NC resta hasta lo que se le debe al proveedor', () => {
  const r = aPagarAgenda([fila('a', 5000, 'p1'), fila('b', 30000, 'p2'), fila('nc', 12100, 'p1', true)])
  assert.equal(r.total, 30000)
  assert.equal(r.descontado, 5000)
})

test('aPagarAgenda: una NC sin proveedor no resta (no se puede usar con otro gasto)', () => {
  const r = aPagarAgenda([fila('a', 100000, null), fila('nc', 12100, null, true)])
  assert.equal(r.total, 100000)
  assert.equal(r.descontado, 0)
})

test('aPagarAgenda: suma las cuotas del mismo proveedor antes de descontar', () => {
  const r = aPagarAgenda([fila('a', 0.1, 'p1'), { ...fila('a', 0.2, 'p1'), nro: 2 }, fila('nc', 0.25, 'p1', true)])
  assert.equal(r.total, 0.05)
  assert.equal(r.descontado, 0.25)
})

// R3 (reunión con Ceci, 23-12): pagar por cuota. La factura de $65.913 es la de la reunión.
const montecarlo = { gastoId: 'm', esNc: false, saldo: 65913, vence: '2027-01-21', fecha: '2026-12-22', cuotas: [
  { nro: 1, vence: '2027-01-21', saldo: 50000 }, { nro: 2, vence: '2027-02-10', saldo: 5000 }, { nro: 3, vence: '2027-03-25', saldo: 10913 },
] }

test('conCuotas: sin marcar nada se paga la primera pendiente; marcadas, de la más vieja en adelante', () => {
  assert.equal(conCuotas([montecarlo], {})[0].saldo, 50000)
  assert.equal(conCuotas([montecarlo], { m: 2 })[0].saldo, 55000)
  assert.equal(conCuotas([montecarlo], { m: 3 })[0].saldo, 65913)
  // Siempre al menos una y nunca más de las que hay.
  assert.equal(conCuotas([montecarlo], { m: 0 })[0].saldo, 50000)
  assert.equal(conCuotas([montecarlo], { m: 9 })[0].saldo, 65913)
})

test('conCuotas: lo que no tiene cuotas (o la nota de crédito) queda igual', () => {
  const items = [f('a', 100, '2026-12-10'), nc('n', 30)]
  assert.deepEqual(conCuotas(items, { a: 1 }), items)
})

test('conCuotas: pagar solo la primera deja el resto del gasto afuera del reparto', () => {
  const r = repartir(conCuotas([montecarlo], {}), 50000, 0)
  assert.deepEqual(r, { aplicaciones: [{ gastoId: 'm', monto: 50000, queda: 0 }], sobra: 0 })
})

test('cuotasAPagar: una línea por cuota marcada, de la que vence antes a la que vence después', () => {
  const otra = f('b', 700, '2027-02-01')
  assert.deepEqual(cuotasAPagar([montecarlo, otra, nc('n', 30)], { m: 2 }), [
    { gastoId: 'm', nro: 1, vence: '2027-01-21', saldo: 50000 },
    { gastoId: 'b', nro: 1, vence: '2027-02-01', saldo: 700 },
    { gastoId: 'm', nro: 2, vence: '2027-02-10', saldo: 5000 },
  ])
})

test('alternarVencimiento: elegir una cuota elige las anteriores del mismo gasto; sacarla saca las siguientes', () => {
  const filas = [
    { gastoId: 'm', nro: 1, vence: '2027-01-21' }, { gastoId: 'x', nro: 1, vence: '2027-01-30' },
    { gastoId: 'm', nro: 2, vence: '2027-02-10' }, { gastoId: 'm', nro: 3, vence: '2027-03-25' },
  ]
  const dos = alternarVencimiento(filas, new Set(['x:1']), filas[2])
  assert.deepEqual([...dos].sort(), ['m:1', 'm:2', 'x:1'])
  assert.deepEqual([...alternarVencimiento(filas, new Set(['m:1', 'm:2', 'm:3', 'x:1']), filas[2])].sort(), ['m:1', 'x:1'])
})

test('alternarVencimiento: el orden es la fecha, no el número de cuota', () => {
  const filas = [{ gastoId: 'm', nro: 2, vence: '2027-01-05' }, { gastoId: 'm', nro: 1, vence: '2027-02-05' }]
  assert.deepEqual([...alternarVencimiento(filas, new Set(), filas[1])].sort(), ['m:1', 'm:2'])
  assert.deepEqual([...alternarVencimiento(filas, new Set(), filas[0])], ['m:2'])
})

test('conCuotas: con una sola cuota pendiente vale el saldo del gasto', () => {
  const uno = { ...f('u', 1200, '2026-12-10'), cuotas: [{ nro: 1, vence: '2026-12-10', saldo: 1000 }] }
  assert.equal(conCuotas([uno], {})[0].saldo, 1200)
  assert.equal(cuotasAPagar([uno], {})[0].saldo, 1200)
})

test('estaPartido: en cuotas aunque le quede una sola; un gasto de un vencimiento, no', () => {
  assert.equal(estaPartido(montecarlo), true)
  assert.equal(estaPartido({ ...montecarlo, cuotas: montecarlo.cuotas.slice(2) }), true)
  assert.equal(estaPartido({ ...montecarlo, cuotas: montecarlo.cuotas.slice(0, 1) }), false)
  assert.equal(estaPartido(f('a', 1, '2026-12-10')), false)
})

// R6: pagarle a un proveedor sin elegir factura.
const enTres = { ...f('t', 300, '2026-12-01'), cuotas: [{ nro: 1, vence: '2026-12-01', saldo: 100 }, { nro: 2, vence: '2027-01-01', saldo: 100 }, { nro: 3, vence: '2027-02-01', saldo: 100 }] }
const plano = r => r.aplicaciones.map(a => [a.gastoId, a.monto, a.queda])

test('repartirPorVencimiento: va por vencimiento aunque las cuotas de dos gastos se crucen', () => {
  const r = repartirPorVencimiento([enTres, f('x', 150, '2026-12-15')], 200, 0)
  assert.deepEqual(plano(r), [['t', 100, 200], ['x', 100, 50]])
  assert.equal(r.sobra, 0)
})

test('repartirPorVencimiento: el importe justo cancela todo; lo que pasa, sobra', () => {
  assert.deepEqual(plano(repartirPorVencimiento([enTres, f('x', 150, '2026-12-15')], 450, 0)), [['t', 300, 0], ['x', 150, 0]])
  assert.equal(repartirPorVencimiento([enTres], 300.5, 0).sobra, 0.5)
})

test('repartirPorVencimiento: suma el saldo a favor y la nota de crédito entera', () => {
  const r = repartirPorVencimiento([nc('n', 50), f('b', 200, '2026-12-20'), f('a', 100, '2026-12-10')], 100, 30)
  assert.deepEqual(plano(r), [['n', -50, 0], ['a', 100, 0], ['b', 80, 120]])
})

test('repartirPorVencimiento: sin importe no le llega a nadie; a igual vencimiento, primero el más viejo', () => {
  assert.deepEqual(plano(repartirPorVencimiento([enTres], 0, 0)), [['t', 0, 300]])
  const r = repartirPorVencimiento([f('a', 100, '2026-12-10', { fecha: '2026-12-05' }), f('z', 100, '2026-12-10', { fecha: '2026-11-05' })], 100, 0)
  assert.deepEqual(r.aplicaciones.filter(a => a.monto > 0).map(a => a.gastoId), ['z'])
})

test('repartirPorVencimiento: centavos sin error de redondeo', () => {
  const r = repartirPorVencimiento([f('a', 0.1, '2026-12-01'), f('b', 0.2, '2026-12-02'), f('c', 10, '2026-12-03')], 0.3, 0)
  assert.deepEqual(plano(r), [['a', 0.1, 0], ['b', 0.2, 0], ['c', 0, 10]])
  assert.equal(r.sobra, 0)
})

test('cuotasCubiertas: las que alcanza a pagar, la última en parte', () => {
  assert.deepEqual(cuotasCubiertas([enTres, f('x', 150, '2026-12-15')], 200).map(c => [c.gastoId, c.nro, c.saldo]), [['t', 1, 100], ['x', 1, 100]])
  assert.deepEqual(cuotasCubiertas([enTres], 0), [])
})

const renglon = (proveedorId, gastoId, importe, vence, extra = {}) => ({ proveedorId, proveedor: `P ${proveedorId}`, gastoId, nro: 1, importe, vence, fecha: vence, esNc: importe < 0, vencido: false, ...extra })

test('filasDeProveedor: solo lo suyo, y las NC mientras quede algo para pagar', () => {
  const filas = [renglon('p', 'a', 100, '2026-12-10'), renglon('q', 'b', 500, '2026-12-10'), renglon('p', 'n2', -60, '2026-12-05'), renglon('p', 'n1', -50, '2026-12-01')]
  assert.deepEqual(filasDeProveedor(filas, 'p').map(x => x.gastoId).sort(), ['a', 'n1'])
  assert.deepEqual(filasDeProveedor([renglon('p', 'a', 100, '2026-12-10'), renglon('p', 'n', -100, '2026-12-01')], 'p').map(x => x.gastoId), ['a'])
})

test('deudoresDeAgenda: uno por proveedor, por nombre, sin los que no tienen deuda ni los gastos sin proveedor', () => {
  const filas = [
    renglon('z', 'a', 100, '2026-12-01', { vencido: true }), renglon('z', 'a', 50, '2027-01-01', { nro: 2 }), renglon('z', 'n', -30, '2026-12-01'),
    renglon('b', 'c', 10.1, '2027-01-01'), renglon('b', 'd', 0.2, '2027-01-01'), renglon('soloNc', 'e', -5, '2026-12-01'), renglon(null, 'g', 900, '2026-12-01'),
  ]
  assert.deepEqual(deudoresDeAgenda(filas), [
    { proveedorId: 'b', proveedor: 'P b', debe: 10.3, gastos: 2, vencido: 0, descuento: 0 },
    { proveedorId: 'z', proveedor: 'P z', debe: 120, gastos: 1, vencido: 100, descuento: 30 },
  ])
})
