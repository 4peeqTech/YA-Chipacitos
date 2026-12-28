import test from 'node:test'
import assert from 'node:assert/strict'
import { crearPedidoDeAcceso, FudoPideEsperar, hastaLaProximaVentana } from './fudoAccesos.ts'
import { crearTurno } from './turno.ts'

// Reloj falso: dormir adelanta la hora y no espera de verdad.
function reloj(inicio) {
  let hora = inicio
  return { ahora: () => hora, dormir: async ms => { hora += ms }, pasa: ms => { hora += ms } }
}

// Fudo como se midió el 28-12: 5 accesos por ventana fija de 20 s; el resto, 429.
function fudo(r, { tarda = 100, usados = 0 } = {}) {
  const porVentana = new Map([[Math.floor(r.ahora() / 20_000), usados]])
  const f = { pedidos: 0, rechazos: 0, juntos: 0, maximo: 0 }
  f.pedir = async clave => {
    f.maximo = Math.max(f.maximo, ++f.juntos)
    await null
    f.pedidos++; r.pasa(tarda); f.juntos--
    const v = Math.floor(r.ahora() / 20_000), n = porVentana.get(v) ?? 0
    if (n >= 5) { f.rechazos++; return 'esperar' }
    porVentana.set(v, n + 1)
    return { token: `acceso ${clave}` }
  }
  return f
}
const ocho = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h']
const armar = (r, f) => crearPedidoDeAcceso({ enFila: crearTurno(Infinity), pedir: f.pedir, ahora: r.ahora, dormir: r.dormir })

test('hasta la próxima ventana: llega al cambio con un margen', () => {
  assert.equal(hastaLaProximaVentana(38_200), 2_800)
  assert.equal(hastaLaProximaVentana(20_000), 21_000)
  assert.equal(hastaLaProximaVentana(39_999), 1_001)
})

test('las 8 sucursales con el acceso vencido consiguen el suyo, de a una y con un solo rechazo', async () => {
  const r = reloj(28_000), f = fudo(r), pedir = armar(r, f)
  const res = await Promise.all(ocho.map(c => pedir(c)))
  assert.deepEqual(res.map(x => x.token), ocho.map(c => `acceso ${c}`))
  assert.equal(f.maximo, 1)
  assert.equal(f.rechazos, 1)
  assert.ok(r.ahora() - 28_000 < 21_000)
})

test('arrancando en cualquier segundo entran todos los que caben en dos ventanas', async () => {
  for (let s = 0; s < 20; s += 0.5) for (const usados of [0, 2, 3, 5]) {
    const r = reloj(s * 1000), f = fudo(r, { usados }), pedir = armar(r, f)
    const res = await Promise.allSettled(ocho.map(c => pedir(c)))
    // `usados`: los que ya gastó otro en esta ventana. Una tercera no se espera: no da el tiempo.
    const bien = res.filter(x => x.status === 'fulfilled').length
    assert.ok(bien >= Math.min(8, 5 - usados + 5), `segundo ${s}, usados ${usados}: ${bien}`)
    assert.ok(r.ahora() - s * 1000 < 35_000, `segundo ${s}, usados ${usados}: tardó ${r.ahora() - s * 1000}`)
  }
})

test('si Fudo no afloja, corta antes de medio minuto con el aviso de esperar', async () => {
  const r = reloj(0)
  const pedir = crearPedidoDeAcceso({ enFila: crearTurno(Infinity), pedir: async () => 'esperar', ahora: r.ahora, dormir: r.dormir })
  const res = await Promise.allSettled(ocho.map(c => pedir(c)))
  assert.ok(res.every(x => x.status === 'rejected' && x.reason instanceof FudoPideEsperar && /429/.test(x.reason.message)))
  assert.ok(r.ahora() < 30_000)
})

test('si Fudo no contesta, las que esperan turno no suman una demora cada una', async () => {
  const r = reloj(0)
  let pedidos = 0
  const pedir = crearPedidoDeAcceso({
    enFila: crearTurno(Infinity), ahora: r.ahora, dormir: r.dormir,
    pedir: async () => { pedidos++; r.pasa(8_000); throw new Error('sin respuesta') },
  })
  const res = await Promise.allSettled(ocho.map(c => pedir(c)))
  assert.ok(res.every(x => x.status === 'rejected'))
  assert.equal(pedidos, 4)
})

test('una clave rechazada falla sola y no frena a las demás', async () => {
  const r = reloj(0), f = fudo(r)
  const pedir = crearPedidoDeAcceso({
    enFila: crearTurno(Infinity), ahora: r.ahora, dormir: r.dormir,
    pedir: async c => { if (c === 'b') throw new Error('Fudo auth failed: 401'); return f.pedir(c) },
  })
  const res = await Promise.allSettled(ocho.map(c => pedir(c)))
  assert.deepEqual(res.map(x => x.status === 'fulfilled'), [true, false, true, true, true, true, true, true])
})
