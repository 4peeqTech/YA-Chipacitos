// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { cuentaQuePide, cuentasParaForma, esCuentaDeIngreso, mueveCuenta, opcionesForma, pagoMueveCuenta, validarIngreso, validarMovimiento, TIPOS_FORMA } from './formas.ts'

const cuentas = [
  { id: 'c1', tipo: 'efectivo', saldo_inicial: 1 },
  { id: 'b1', tipo: 'banco', saldo_inicial: 1 },
  { id: 'm1', tipo: 'mercado_pago', saldo_inicial: 1 },
  { id: 't1', tipo: 'tarjeta', saldo_inicial: 1 },
  { id: 'o1', tipo: 'otra', saldo_inicial: 1 },
]
const ids = (xs) => xs.map((c) => c.id)

test('mueveCuenta: misma regla que v_cuentas_movimientos', () => {
  for (const t of ['efectivo', 'transferencia', 'debito_automatico', 'tarjeta']) assert.equal(mueveCuenta(t), true, t)
  for (const t of ['cheque_propio', 'echeq_propio', 'cheque_terceros', 'cta_cte', 'saldo_a_favor']) assert.equal(mueveCuenta(t), false, t)
  // Una forma que no está en la tabla no tiene tipo: no mueve nada (queda «sin cuenta»).
  assert.equal(mueveCuenta(null), false)
})

test('pagoMueveCuenta: solo si el tipo de la cuenta coincide con la forma (_forma_mueve_cuenta)', () => {
  assert.equal(pagoMueveCuenta('efectivo', 'efectivo'), true)
  assert.equal(pagoMueveCuenta('transferencia', 'banco'), true)
  assert.equal(pagoMueveCuenta('debito_automatico', 'mercado_pago'), true)
  assert.equal(pagoMueveCuenta('tarjeta', 'tarjeta'), true)
  // Fudo registra la caja del local también para débito y transferencia.
  assert.equal(pagoMueveCuenta('transferencia', 'efectivo'), false)
  assert.equal(pagoMueveCuenta('efectivo', 'banco'), false)
  assert.equal(pagoMueveCuenta('tarjeta', 'banco'), false)
  assert.equal(pagoMueveCuenta('cheque_propio', 'banco'), false)
  assert.equal(pagoMueveCuenta('cta_cte', 'efectivo'), false)
  assert.equal(pagoMueveCuenta(null, 'efectivo'), false)
})

test('cuentaQuePide: qué cuenta lleva cada forma', () => {
  assert.deepEqual(cuentaQuePide('efectivo'), ['efectivo'])
  assert.deepEqual(cuentaQuePide('transferencia'), ['banco', 'mercado_pago', 'otra'])
  assert.deepEqual(cuentaQuePide('debito_automatico'), ['banco', 'mercado_pago', 'otra'])
  assert.deepEqual(cuentaQuePide('cheque_propio'), ['banco'])
  assert.deepEqual(cuentaQuePide('echeq_propio'), ['banco'])
  assert.deepEqual(cuentaQuePide('tarjeta'), ['tarjeta'])
  assert.equal(cuentaQuePide('cheque_terceros'), null)
  assert.equal(cuentaQuePide('cta_cte'), null)
  assert.equal(cuentaQuePide('saldo_a_favor'), null)
})

test('cuentasParaForma filtra por tipo de cuenta', () => {
  assert.deepEqual(ids(cuentasParaForma('efectivo', cuentas)), ['c1'])
  assert.deepEqual(ids(cuentasParaForma('transferencia', cuentas)), ['b1', 'm1', 'o1'])
  assert.deepEqual(ids(cuentasParaForma('tarjeta', cuentas)), ['t1'])
  assert.deepEqual(cuentasParaForma('cta_cte', cuentas), [])
})

test('TIPOS_FORMA tiene etiqueta para los 11 tipos (formas_pago_tipo_check)', () => {
  assert.equal(Object.keys(TIPOS_FORMA).length, 11)
  // La liquidación no mueve cuentas: la plata se movió con las transferencias de la liquidación.
  assert.equal(TIPOS_FORMA.liquidacion.mueve, false)
  assert.equal(mueveCuenta('echeq_terceros'), false)
  assert.equal(cuentaQuePide('echeq_terceros'), null)
  for (const [k, v] of Object.entries(TIPOS_FORMA)) assert.ok(v.etiqueta, k)
})

const caja = (id, tipo, conSaldo = true) => ({ id, nombre: id, tipo, saldo_inicial: conSaldo ? 0 : null })

test('validarMovimiento: mismos rechazos que movimientos_registrar', () => {
  const cl = caja('Caja local', 'efectivo'), cf = caja('Caja fábrica', 'efectivo')
  const bco = caja('Banco', 'banco'), sin = caja('MP', 'mercado_pago', false), tj = caja('Visa', 'tarjeta')
  assert.equal(validarMovimiento({ tipo: 'rendicion_efectivo', origen: cl, destino: cf, importe: 100 }), null)
  assert.equal(validarMovimiento({ tipo: 'deposito', origen: cl, destino: bco, importe: 100 }), null)
  assert.equal(validarMovimiento({ tipo: 'extraccion', origen: bco, destino: cl, importe: 100 }), null)
  assert.equal(validarMovimiento({ tipo: 'transferencia', origen: bco, destino: cl, importe: 1 }), null)

  assert.match(validarMovimiento({ tipo: 'transferencia', origen: null, destino: cl, importe: 1 }), /^Elegí de qué cuenta sale/)
  assert.match(validarMovimiento({ tipo: 'transferencia', origen: cl, destino: cl, importe: 1 }), /^Elegí dos cuentas distintas/)
  assert.match(validarMovimiento({ tipo: 'transferencia', origen: cl, destino: bco, importe: 0 }), /^El importe tiene que ser mayor que cero/)
  assert.match(validarMovimiento({ tipo: 'transferencia', origen: cl, destino: bco, importe: null }), /^El importe tiene que ser mayor que cero/)
  assert.match(validarMovimiento({ tipo: 'transferencia', origen: bco, destino: sin, importe: 1 }), /^Cargá el saldo inicial de MP/)
  assert.match(validarMovimiento({ tipo: 'transferencia', origen: bco, destino: tj, importe: 1 }), /^Las tarjetas se mueven desde/)
  assert.match(validarMovimiento({ tipo: 'rendicion_efectivo', origen: bco, destino: cf, importe: 1 }), /^La rendición de efectivo va de una caja a otra/)
  assert.match(validarMovimiento({ tipo: 'deposito', origen: bco, destino: cl, importe: 1 }), /^El depósito sale de una caja/)
  assert.match(validarMovimiento({ tipo: 'extraccion', origen: cl, destino: bco, importe: 1 }), /^La extracción sale de un banco/)
})

test('validarIngreso: mismos rechazos que ingresos_registrar', () => {
  const bco = caja('Banco', 'banco'), sin = caja('MP', 'mercado_pago', false), tj = caja('Visa', 'tarjeta')
  const capital = { nombre: 'Capital y aportes', tipo: 'Patrimonio neto', imputable: true }
  const prestamo = { nombre: 'Préstamos del socio', tipo: 'Patrimonial · Pasivo', imputable: true }
  const titulo = { nombre: 'Capital y resultados', tipo: 'Patrimonio neto', imputable: false }
  const resultado = { nombre: 'Intereses de préstamos', tipo: 'Resultado · Costo y gasto', imputable: true }
  assert.equal(validarIngreso({ destino: bco, cuentaPlan: capital, importe: 500 }), null)
  assert.equal(validarIngreso({ destino: bco, cuentaPlan: prestamo, importe: 0.01 }), null)

  assert.match(validarIngreso({ destino: null, cuentaPlan: capital, importe: 1 }), /^Elegí en qué cuenta entra/)
  assert.match(validarIngreso({ destino: bco, cuentaPlan: capital, importe: 0 }), /^El importe tiene que ser mayor que cero/)
  assert.match(validarIngreso({ destino: bco, cuentaPlan: null, importe: 1 }), /^Elegí de dónde viene la plata/)
  assert.match(validarIngreso({ destino: bco, cuentaPlan: titulo, importe: 1 }), /no a Capital y resultados\.$/)
  assert.match(validarIngreso({ destino: bco, cuentaPlan: resultado, importe: 1 }), /no a Intereses de préstamos\.$/)
  assert.match(validarIngreso({ destino: sin, cuentaPlan: capital, importe: 1 }), /^Cargá el saldo inicial de MP/)
  assert.match(validarIngreso({ destino: tj, cuentaPlan: capital, importe: 1 }), /^A una tarjeta no entra un ingreso/)
})

test('opcionesForma: la que tenía el gasto se ve aunque esté apagada, y no se ofrece a los demás', () => {
  assert.deepEqual(opcionesForma(['Efectivo', 'Transferencia'], 'Mixto').map(o => o.value), ['Efectivo', 'Transferencia', 'Mixto'])
  assert.equal(opcionesForma(['Efectivo'], 'Mixto')[1].label, 'Mixto (la que tenía)')
  for (const actual of ['Efectivo', null, undefined, '']) assert.deepEqual(opcionesForma(['Efectivo'], actual), [{ value: 'Efectivo', label: 'Efectivo' }])
})

test('esCuentaDeIngreso: solo aportes y préstamos (QA 22-12)', () => {
  for (const c of ['3.2.01.01', '2.4.01.01', '2.4.01.02']) assert.equal(esCuentaDeIngreso(c), true, c)
  // Retiros, resultados acumulados, proveedores, sueldos, planes fiscales y el título Préstamos.
  for (const c of ['3.1.01.01', '3.2.01.02', '2.1.01.01', '2.2.01.01', '2.3.01.04', '2.4.01', '']) assert.equal(esCuentaDeIngreso(c), false, c)
})
