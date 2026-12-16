// Carga inicial de las ventas de los locales con Posberry (Goya, Ituzaingó) → fudo_cobros_dia.
//
//   npx tsx scripts/posberry-locales-carga.ts 2026-10-01            (desde esa fecha hasta hoy)
//   npx tsx scripts/posberry-locales-carga.ts 2026-10-01 2026-11-30
//
// Solo lee Posberry. Usa la base de .env.local y va de a 62 días (lo que acepta
// fudo_cobros_aplicar). En la salida a producción se corre con las variables de
// producción (NEXT_PUBLIC_SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY en el entorno).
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

async function main() {
  const { hoyISOArgentina } = await import('../lib/fechas')
  const { importarCobrosPosberryLocales } = await import('../lib/gastos/cobrosPosberrySync')
  const desde = process.argv[2]
  const hasta = process.argv[3] ?? hoyISOArgentina()
  if (!FECHA.test(desde ?? '') || !FECHA.test(hasta) || hasta < desde) {
    console.error('Uso: npx tsx scripts/posberry-locales-carga.ts AAAA-MM-DD [AAAA-MM-DD]')
    process.exit(1)
  }
  console.log(`Base: ${new URL(url).hostname.split('.')[0]} · ${desde} a ${hasta}`)
  for (let d = desde; d <= hasta; d = sumarDias(d, 61)) {
    const h = sumarDias(d, 60) < hasta ? sumarDias(d, 60) : hasta
    const r = await importarCobrosPosberryLocales(supabase, { origen: 'script', rango: { desde: d, hasta: h } })
    for (const l of r) console.log(`  ${l.local} ${d}–${h}: ${l.ok ? `${l.filas} filas` : `ERROR ${l.error}`}`)
  }
}

main().catch(e => { console.error(e); process.exit(1) })
