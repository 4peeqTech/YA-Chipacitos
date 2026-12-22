// npm test
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { armarProyeccion, diasQueSeCobran, promedioFudo, sumarDias, venceResumen } from './proyeccion.ts'

const HOY = '2026-12-15'
const f = (tipo, fecha, importe, extra = {}) => ({
  tipo, fecha, importe, descripcion: extra.descripcion ?? tipo, detalle: extra.detalle ?? null, unidad: extra.unidad ?? null, refId: null,
})

test('el saldo arrastra de una semana a la otra', () => {
  const p = armarProyeccion([
    f('saldo', HOY, 1000),
    f('saldo', HOY, 500),
    f('vencimiento', '2026-12-16', 300),
    f('cheque_terceros', '2026-12-23', 200),
    f('vencimiento', '2026-12-29', 2000),
  ], HOY)
  assert.equal(p.saldoInicial, 1500)
  assert.deepEqual(p.semanas.map(s => [s.desde, s.hasta]).slice(0, 3), [
    ['2026-12-15', '2026-12-21'], ['2026-12-22', '2026-12-28'], ['2026-12-29', '2027-01-04'],
  ])
  assert.deepEqual(p.semanas.slice(0, 3).map(s => [s.inicio, s.entra, s.sale, s.fin]), [
    [1500, 0, 300, 1200], [1200, 200, 0, 1400], [1400, 0, 2000, -600],
  ])
  assert.equal(p.primeraEnRojo, 2)
  assert.equal(p.semanas[5].fin, -600)
})

test('lo vencido va a la semana 1 solo si se cuenta', () => {
  const fuentes = [f('saldo', HOY, 1000), f('vencimiento', '2026-11-01', 400), f('vencimiento', HOY, 100)]
  const con = armarProyeccion(fuentes, HOY)
  assert.equal(con.semanas[0].sale, 500)
  assert.deepEqual(con.semanas[0].salidas.map(g => [g.clave, g.total]), [['vencido', 400], ['vencimientos', 100]])
  assert.deepEqual(con.vencido, { total: 400, cantidad: 1, contado: true })

  const sin = armarProyeccion(fuentes, HOY, { contarVencido: false })
  assert.equal(sin.semanas[0].sale, 100)
  assert.deepEqual(sin.vencido, { total: 400, cantidad: 1, contado: false })
})

test('un cheque atrasado (propio sin debitar o de terceros en cartera) cae en la semana 1', () => {
  const p = armarProyeccion([f('cheque_propio', '2026-12-10', 80), f('cheque_terceros', '2026-12-01', 50)], HOY)
  assert.equal(p.semanas[0].sale, 80)
  assert.equal(p.semanas[0].entra, 50)
  assert.equal(p.semanas[0].salidas[0].lineas[0].atrasado, true)
})

test('lo que cae después del horizonte no entra', () => {
  const p = armarProyeccion([f('vencimiento', '2027-01-26', 999), f('vencimiento', '2027-01-25', 1)], HOY)
  assert.equal(p.semanas.reduce((s, x) => s + x.sale, 0), 1)
  assert.equal(p.semanas[5].hasta, '2027-01-25')
})

test('Fudo: promedio semanal por local con la ventana desde el primer día con datos', () => {
  const filas = [
    // Local con los 28 días: 28 × 100 = 2800 → 700 por semana.
    ...Array.from({ length: 28 }, (_, i) => f('fudo', sumarDias('2026-11-17', i), 100, { unidad: 'YA! VERA' })),
    // Local conectado hace 7 días (del 08 al 14): 700 → 700 por semana.
    ...Array.from({ length: 7 }, (_, i) => f('fudo', `2026-12-${String(8 + i).padStart(2, '0')}`, 100, { unidad: 'YA! CORDOBA' })),
    // Hoy y antes de la ventana no cuentan.
    f('fudo', HOY, 99999, { unidad: 'YA! VERA' }),
    f('fudo', '2026-11-16', 99999, { unidad: 'YA! VERA' }),
  ]
  const locales = promedioFudo(filas, HOY)
  assert.deepEqual(locales.map(l => [l.local, l.dias, l.semanal]), [['YA! CORDOBA', 7, 700], ['YA! VERA', 28, 700]])

  const p = armarProyeccion(filas, HOY)
  assert.equal(p.fudo.semanal, 1400)
  assert.ok(p.semanas.every(s => s.entra === 1400))
})

test('Fudo: un día sin ventas dentro de la ventana cuenta como cero', () => {
  const locales = promedioFudo([f('fudo', '2026-12-08', 700, { unidad: 'A' }), f('fudo', '2026-12-14', 700, { unidad: 'A' })], HOY)
  assert.deepEqual(locales.map(l => [l.dias, l.semanal]), [[7, 1400]])
})

test('T8: días de una semana que se cobran según los días de acreditación', () => {
  assert.deepEqual([0, 1, 2].map(i => diasQueSeCobran(i, 0)), [7, 7, 7])
  assert.deepEqual([0, 1, 2].map(i => diasQueSeCobran(i, 3)), [4, 7, 7])
  assert.deepEqual([0, 1, 2].map(i => diasQueSeCobran(i, 10)), [0, 4, 7])
  assert.deepEqual([0, 1].map(i => diasQueSeCobran(i, 7)), [0, 7])
})

test('T8: Fudo por medio, uno con 0 y otro con 3 días de acreditación', () => {
  // 28 días con 100 en efectivo (0 días) y 70 en tarjeta (3 días): 700 y 490 por semana.
  const filas = Array.from({ length: 28 }, (_, i) => sumarDias('2026-11-17', i)).flatMap(d => [
    f('fudo', d, 100, { unidad: 'YA! VERA', descripcion: 'Efectivo', detalle: '0' }),
    f('fudo', d, 70, { unidad: 'YA! VERA', descripcion: 'Tarjeta de crédito', detalle: '3' }),
  ])
  const [vera] = promedioFudo(filas, HOY)
  assert.equal(vera.semanal, 1190)
  assert.deepEqual(vera.medios.map(m => [m.medio, m.acreditacion, m.semanal]), [['Efectivo', 0, 700], ['Tarjeta de crédito', 3, 490]])

  const p = armarProyeccion(filas, HOY)
  assert.equal(p.fudo.semanal, 1190)
  // Semana 1: el efectivo entero y 4 de los 7 días de tarjeta (lo vendido hoy, mañana y pasado entra la semana que viene).
  assert.equal(p.semanas[0].entra, 700 + 280)
  assert.ok(p.semanas.slice(1).every(s => s.entra === 1190))
  assert.match(p.semanas[0].entradas[0].lineas[0].detalle, /se acredita después/)
  assert.doesNotMatch(p.semanas[1].entradas[0].lineas[0].detalle, /se acredita después/)
})

test('tarjeta: vence diez días después del cierre; sin cierre, del último día del mes', () => {
  assert.equal(venceResumen('2027-01-01', 25), '2027-02-04')
  assert.equal(venceResumen('2027-02-01', 31), '2027-03-10')
  assert.equal(venceResumen('2026-12-01', null), '2027-01-10')
  const p = armarProyeccion([
    f('tarjeta', '2026-12-01', 300, { detalle: '5' }), // vencía el 15-12: semana 1
    f('tarjeta', '2026-12-01', 200, { detalle: '20' }), // vence el 30-12: semana 3
    f('tarjeta', null, 50), // deuda anterior: semana 1
  ], HOY)
  assert.equal(p.semanas[0].sale, 350)
  assert.equal(p.semanas[2].sale, 200)
  assert.equal(p.semanas[0].salidas[0].lineas.find(l => l.importe === 50).detalle, 'deuda anterior a la carga')
})

test('lo que deben los clientes no entra en ninguna semana', () => {
  const p = armarProyeccion([f('cliente', '2026-10-01', 5000, { descripcion: 'Cliente 1' }), f('cliente', '2026-11-01', 7000, { descripcion: 'Cliente 2' })], HOY)
  assert.equal(p.clientes.total, 12000)
  assert.deepEqual(p.clientes.lineas.map(l => l.descripcion), ['Cliente 2', 'Cliente 1'])
  assert.ok(p.semanas.every(s => s.entra === 0))
})

test('los grupos salen en orden y redondeados a centavos', () => {
  const p = armarProyeccion([
    f('recurrente', '2026-12-20', 10.005),
    f('cheque_propio', '2026-12-18', 0.1),
    f('vencimiento', '2026-12-17', 0.2),
  ], HOY)
  assert.deepEqual(p.semanas[0].salidas.map(g => g.clave), ['vencimientos', 'cheques_propios', 'recurrentes'])
  assert.equal(p.semanas[0].sale, 10.31)
})
