// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { sumarVentasMayorista } from './ventasMayorista.ts'

const fv = (total, extra = {}) => ({ total, es_nc: false, anulada: false, es_sucursal: false, ...extra })

test('sumarVentasMayorista: separa lo vendido a clientes y a los locales', () => {
  const r = sumarVentasMayorista([fv(1000), fv(2500.5, { es_sucursal: true }), fv(300)])
  assert.deepEqual(r, { total: 3800.5, aClientes: 1300, aLocales: 2500.5, facturas: 3 })
})

test('sumarVentasMayorista: la nota de crédito resta y no cuenta como venta', () => {
  const r = sumarVentasMayorista([fv(1000), fv(200, { es_nc: true }), fv(500, { es_sucursal: true }), fv(50, { es_nc: true, es_sucursal: true })])
  assert.deepEqual(r, { total: 1250, aClientes: 800, aLocales: 450, facturas: 2 })
})

test('sumarVentasMayorista: las anuladas no suman', () => {
  const r = sumarVentasMayorista([fv(1000), fv(9999, { anulada: true }), fv(70, { es_nc: true, anulada: true })])
  assert.deepEqual(r, { total: 1000, aClientes: 1000, aLocales: 0, facturas: 1 })
})

test('sumarVentasMayorista: sin facturas da null (la fábrica se ve sin ventas)', () => {
  assert.equal(sumarVentasMayorista([]), null)
  assert.equal(sumarVentasMayorista([fv(10, { anulada: true })]), null)
})

test('sumarVentasMayorista: redondea a centavos', () => {
  const r = sumarVentasMayorista([fv(0.1), fv(0.2), fv(0.1, { es_sucursal: true }), fv(0.2, { es_sucursal: true })])
  assert.equal(r.aClientes, 0.3)
  assert.equal(r.aLocales, 0.3)
  assert.equal(r.total, 0.6)
})
