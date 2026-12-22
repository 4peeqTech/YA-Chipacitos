// El mes del Resumen, el IVA de las ventas y las compras a la fábrica (T12). Correr: npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { conComprasDePosberry, mesInicial, rangoDelMes, sumarIvaVentas, ventasSinIva } from './resumenMes.ts'

test('abre en el último mes cerrado', () => {
  assert.equal(mesInicial(['2026-09', '2026-10'], '2026-12-22'), '2026-10')
})
test('sin meses cerrados abre en el anterior, también en enero', () => {
  assert.equal(mesInicial([], '2026-12-22'), '2026-11')
  assert.equal(mesInicial([], '2027-01-05'), '2026-12')
})

test('un mes pasado va entero', () => {
  assert.deepEqual(rangoDelMes('2026-11', '2026-12-22'), { desde: '2026-11-01', hasta: '2026-11-30', parcial: false })
  assert.deepEqual(rangoDelMes('2028-02', '2028-03-01'), { desde: '2028-02-01', hasta: '2028-02-29', parcial: false })
})
test('el mes en curso llega hasta hoy y es parcial, incluso el último día', () => {
  assert.deepEqual(rangoDelMes('2026-12', '2026-12-22'), { desde: '2026-12-01', hasta: '2026-12-22', parcial: true })
  assert.equal(rangoDelMes('2026-12', '2026-12-31').parcial, true)
})
test('un mes mal escrito o que no empezó no tiene rango', () => {
  assert.equal(rangoDelMes('2026-13', '2026-12-22'), null)
  assert.equal(rangoDelMes('2027-01', '2026-12-22'), null)
  assert.equal(rangoDelMes('hola', '2026-12-22'), null)
})

test('el IVA de las ventas: las NC restan', () => {
  assert.deepEqual(sumarIvaVentas([
    { tipo: 'FCB', iva: '210.50' }, { tipo: 'FCA', iva: 100 }, { tipo: 'NCB', iva: 10.25 },
  ]), { iva: 300.25, comprobantes: 3 })
})
test('sin comprobantes no es IVA 0: no se sabe', () => {
  assert.equal(sumarIvaVentas([]), null)
})
test('con facturas C el IVA es 0 de verdad', () => {
  assert.deepEqual(sumarIvaVentas([{ tipo: 'FCC', iva: 0 }]), { iva: 0, comprobantes: 1 })
})

test('Córdoba, 1 al 21 de diciembre: lo cobrado menos el IVA de sus comprobantes', () => {
  assert.equal(ventasSinIva(17391040, { iva: 1632271, comprobantes: 900 }), 15758769)
})
test('sin comprobantes va lo cobrado, completo: nunca se divide por 1,21', () => {
  assert.equal(ventasSinIva(1210, null), 1210)
})

const fila = (o = {}) => ({ gasto_id: 'g1', unidad: 'YA! CORDOBA', cuenta: '5.1.04.01', uso_gastos: 'compra_interna', costo: 1000, ...o })
const posberry = { 'YA! CORDOBA': { importe: 900, facturas: 3 } }

test('las compras de Posberry reemplazan a las de Fudo: no suman las dos', () => {
  const r = conComprasDePosberry([fila()], { g1: 'fabrica' }, posberry, ['YA! CORDOBA'])
  assert.deepEqual(r.map(x => [x.unidad, x.cuenta, x.uso_gastos, x.costo]), [['YA! CORDOBA', '5.1.04.01', 'compra_interna', 900]])
})
test('se conserva lo comprado a la churrería, a otro local y el resto de los gastos', () => {
  const r = conComprasDePosberry([
    fila(), fila({ gasto_id: 'ch', costo: 104 }), fila({ gasto_id: 'ot', costo: 13.8 }), fila({ gasto_id: 'luz', cuenta: '5.2', uso_gastos: 'gasto', costo: 50 }),
  ], { g1: 'fabrica', ch: 'churreria', ot: 'otro_local' }, posberry, ['YA! CORDOBA'])
  assert.deepEqual(r.map(x => x.costo).sort((a, b) => a - b), [13.8, 50, 104, 900])
})
test('un local que no cargó nada en Fudo tiene igual sus compras', () => {
  const r = conComprasDePosberry([], {}, { 'YA! GOYA': { importe: 7634101.7, facturas: 5 } }, ['YA! GOYA'])
  assert.deepEqual(r.map(x => [x.unidad, x.costo]), [['YA! GOYA', 7634101.7]])
})
test('vinculado y sin facturas en el mes: lo de Fudo tampoco cuenta', () => {
  assert.deepEqual(conComprasDePosberry([fila()], { g1: 'fabrica' }, {}, ['YA! CORDOBA']), [])
})
test('un local sin cliente en Posberry se queda con lo que cargó en Fudo', () => {
  assert.equal(conComprasDePosberry([fila()], { g1: 'fabrica' }, {}, []).length, 1)
})
test('una compra interna sin origen conocido es de la fábrica', () => {
  assert.deepEqual(conComprasDePosberry([fila({ gasto_id: 'x' })], {}, {}, ['YA! CORDOBA']), [])
})
