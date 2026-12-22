// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { COLUMNAS_CSV, encabezadoCsv, filasCsv } from './exportar.ts'

const base = {
  fecha: '2026-12-05', periodo: '2026-12', local: 'YA! VERA', proveedor_nombre: 'Distribuidora; Sur', fudo_proveedor: null,
  cuenta: '5.1.01.01', cuenta_nombre: 'Materia prima', comprobante_tipo: 'A', comprobante_numero: '0001-00001234',
  neto: 1000, iva_21: 210, iva_10_5: null, iva_27: null, monto: 1210, estado: 'Parcial', pagado: 500, saldo: 710,
  origen: 'manual', signo: 1, uso_gastos: 'gasto',
}

test('encabezado: BOM, «;» y las 13 columnas del ticket', () => {
  const e = encabezadoCsv()
  assert.ok(e.startsWith('﻿Fecha;Mes;Local;Proveedor;Cuenta;Comprobante;Neto;IVA;Total;Estado;Pagado;Saldo;Origen'))
  assert.ok(e.endsWith('\r\n'))
  assert.equal(COLUMNAS_CSV.length, 13)
})

test('una factura: fecha dd/mm/aaaa, coma decimal y el texto con «;» entre comillas', () => {
  assert.equal(filasCsv([base]),
    '05/12/2026;2026-12;YA! VERA;"Distribuidora; Sur";5.1.01.01 Materia prima;Factura A 0001-00001234;1000,00;210,00;1210,00;Parcial;500,00;710,00;Cargado acá\r\n')
})

const simple = { ...base, proveedor_nombre: 'Distribuidora Sur' }

test('nota de crédito en negativo; IVA suma las tres alícuotas', () => {
  const nc = { ...simple, signo: -1, comprobante_tipo: 'NC', iva_21: 21, iva_10_5: 10.5, iva_27: 0.27, neto: 100, monto: 131.77, pagado: 0, saldo: 131.77 }
  const c = filasCsv([nc]).trim().split(';')
  assert.equal(c[5], 'Nota de crédito 0001-00001234')
  assert.deepEqual(c.slice(6, 9), ['-100,00', '-31,77', '-131,77'])
  assert.deepEqual(c.slice(10, 12), ['0,00', '-131,77'])
})

test('Fudo sin clasificar ni neto: celdas vacías, proveedor de Fudo y estado Solo IVA', () => {
  const f = { ...simple, origen: 'fudo', proveedor_nombre: null, fudo_proveedor: 'Verdulería', cuenta: null, cuenta_nombre: null,
    comprobante_tipo: null, comprobante_numero: null, neto: null, iva_21: null }
  assert.deepEqual(filasCsv([f]).trim().split(';').slice(3, 8), ['Verdulería', 'Sin clasificar', '', '', ''])
  assert.equal(filasCsv([{ ...simple, uso_gastos: 'solo_iva', estado: 'Pendiente de pago' }]).split(';')[9], 'Solo IVA')
  assert.equal(filasCsv([{ ...simple, uso_gastos: 'solo_iva', estado: 'Anulado' }]).split(';')[9], 'Anulado')
  assert.equal(filasCsv([{ ...simple, origen: 'local' }]).trim().split(';')[12], 'Cargado por el local')
  assert.equal(filasCsv([{ ...simple, periodo: null, fecha: '2026-11-30' }]).split(';')[1], '2026-11')
})
