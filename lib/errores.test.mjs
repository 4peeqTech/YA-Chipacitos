// npm test (node --test; Node 24 corre el .ts sin compilar).
import { test } from 'node:test'
import assert from 'node:assert/strict'
import { esCorteDeConexion, mensajeError, sinConfirmar } from './errores.ts'

test('esCorteDeConexion: cómo lo dice cada navegador', () => {
  for (const m of ['Failed to fetch', 'Load failed', 'NetworkError when attempting to fetch resource.', 'The network connection was lost.', 'The Internet connection appears to be offline.', 'fetch failed'])
    assert.equal(esCorteDeConexion(new TypeError(m)), true, m)
  for (const e of [new Error('An unexpected response was received from the server.'), { code: '23505', message: 'x' }, null, undefined])
    assert.equal(esCorteDeConexion(e), false)
})

test('mensajeError: el corte en iPhone también se entiende', t => {
  t.mock.method(console, 'error', () => {})
  assert.equal(mensajeError(new TypeError('Load failed'), 'x'), 'Sin conexión. Revisá internet y probá de nuevo.')
})

test('sinConfirmar: nunca afirma que no se guardó', t => {
  t.mock.method(console, 'error', () => {})
  assert.equal(sinConfirmar(new TypeError('Failed to fetch'), 'el pago quedó registrado'), 'Se cortó la conexión y no sabemos si el pago quedó registrado.')
  assert.equal(sinConfirmar(new Error('500'), 'el pago quedó registrado'), 'Algo falló y no sabemos si el pago quedó registrado.')
})
