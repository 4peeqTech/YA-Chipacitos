// Carga de historia de las ventas de los locales con Fudo → fudo_cobros_dia (T8, 22-12): la
// proyección de fondos promedia los últimos 28 días por medio de pago, y la importación
// diaria solo trae desde la última vez.
//
//   npx tsx scripts/fudo-cobros-carga.ts 2026-11-01            (desde esa fecha hasta hoy)
//   npx tsx scripts/fudo-cobros-carga.ts 2026-11-01 2026-11-30
//
// Solo lee Fudo. Usa la base de .env.local y va de a 15 días por local, con las mismas funciones
// que la importación diaria (leerCobrosFudo + fudo_cobros_aplicar, origen «script»): reemplaza
// lo que haya en cada tramo y siembra los medios nuevos en Parámetros › Medios de pago. Lo
// anterior al saldo inicial de cada cuenta no cambia ningún saldo. En la salida a producción se
// corre con las variables de producción (NEXT_PUBLIC_SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY).
import { readFileSync } from 'node:fs'
import { createClient } from '@supabase/supabase-js'
import type { Database } from '../lib/database.types'

for (const linea of readFileSync('.env.local', 'utf8').split(/\r?\n/)) {
  const m = /^([A-Z0-9_]+)=(.*)$/.exec(linea)
  if (m && process.env[m[1]] === undefined) process.env[m[1]] = m[2].replace(/^"|"$/g, '')
}
const url = process.env.NEXT_PUBLIC_SUPABASE_URL ?? ''
const supabase = createClient<Database>(url, process.env.SUPABASE_SERVICE_ROLE_KEY!, { auth: { persistSession: false } })

const FECHA = /^\d{4}-\d{2}-\d{2}$/
const sumarDias = (d: string, n: number) => new Date(Date.parse(`${d}T12:00:00Z`) + n * 86_400_000).toISOString().slice(0, 10)
const TRAMO = 15
const esperar = (ms: number) => new Promise(r => setTimeout(r, ms))
const mensaje = (e: unknown) => (e instanceof Error ? e.message : typeof e === 'object' && e && 'message' in e ? String(e.message) : String(e))

async function main() {
  const { hoyISOArgentina } = await import('../lib/fechas')
  const { leerCobrosFudo } = await import('../lib/gastos/cobrosFudoSync')
  const desde = process.argv[2]
  const hasta = process.argv[3] ?? hoyISOArgentina()
  if (!FECHA.test(desde ?? '') || !FECHA.test(hasta) || hasta < desde) {
    console.error('Uso: npx tsx scripts/fudo-cobros-carga.ts AAAA-MM-DD [AAAA-MM-DD]')
    process.exit(1)
  }
  console.log(`Base: ${url}`)
  const { data: locales, error } = await supabase.from('locales_config').select('sucursal, activo').eq('tiene_fudo', true).order('sucursal')
  if (error) throw error
  let fallas = 0
  for (const { sucursal: local } of (locales ?? []).filter(l => l.activo !== false)) {
    let filas = 0
    let total = 0
    for (let d = desde; d <= hasta; d = sumarDias(d, TRAMO)) {
      const h = sumarDias(d, TRAMO - 1) < hasta ? sumarDias(d, TRAMO - 1) : hasta
      try {
        let leidas
        try {
          leidas = await leerCobrosFudo(local, d, h)
        } catch (e) {
          // Fudo pidió esperar: un reintento.
          if (!/429/.test(mensaje(e))) throw e
          await esperar(60_000)
          leidas = await leerCobrosFudo(local, d, h)
        }
        const { data, error: e } = await supabase.rpc('fudo_cobros_aplicar', {
          p_local: local, p_desde: d, p_hasta: h, p_origen: 'script',
          p_filas: leidas as unknown as Database['public']['Functions']['fudo_cobros_aplicar']['Args']['p_filas'],
        })
        if (e) throw e
        const r = data as { filas?: number; total?: number; meses_cerrados?: string[] | null } | null
        filas += Number(r?.filas ?? 0)
        total += Number(r?.total ?? 0)
        if (r?.meses_cerrados?.length) console.warn(`  ${local} ${d} a ${h}: cambió meses cerrados ${r.meses_cerrados.join(', ')}`)
      } catch (e) {
        fallas++
        console.error(`  ${local} ${d} a ${h}: ${mensaje(e)}`)
      }
    }
    console.log(`${local}: ${filas} filas, $ ${total.toLocaleString('es-AR', { minimumFractionDigits: 2 })}`)
  }
  if (fallas) {
    console.error(`${fallas} tramos fallaron: volvé a correrlo con esas fechas.`)
    process.exit(1)
  }
}

main().catch(e => { console.error(e); process.exit(1) })
