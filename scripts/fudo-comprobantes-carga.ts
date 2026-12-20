// Carga inicial de las facturas de los locales con Fudo → fudo_comprobantes (IVA de los locales, 20-12).
//
//   npx tsx scripts/fudo-comprobantes-carga.ts 2026-10-01            (desde esa fecha hasta hoy)
//   npx tsx scripts/fudo-comprobantes-carga.ts 2026-10-01 2026-11-30
//
// Solo lee Fudo. Usa la base de .env.local y va de a 15 días por local (Fudo pagina de a 500).
// Después, la importación diaria de cobros trae las nuevas. En la salida a producción se corre
// con las variables de producción (NEXT_PUBLIC_SUPABASE_URL y SUPABASE_SERVICE_ROLE_KEY).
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

async function main() {
  const { hoyISOArgentina } = await import('../lib/fechas')
  const { importarComprobantesLocal } = await import('../lib/gastos/cobrosFudoSync')
  const desde = process.argv[2]
  const hasta = process.argv[3] ?? hoyISOArgentina()
  if (!FECHA.test(desde ?? '') || !FECHA.test(hasta) || hasta < desde) {
    console.error('Uso: npx tsx scripts/fudo-comprobantes-carga.ts AAAA-MM-DD [AAAA-MM-DD]')
    process.exit(1)
  }
  console.log(`Base: ${url}`)
  const { data: locales, error } = await supabase.from('locales_config').select('sucursal, activo').eq('tiene_fudo', true).order('sucursal')
  if (error) throw error
  for (const { sucursal: local } of (locales ?? []).filter(l => l.activo !== false)) {
    let total = 0
    for (let d = desde; d <= hasta; d = sumarDias(d, TRAMO)) {
      const h = sumarDias(d, TRAMO - 1) < hasta ? sumarDias(d, TRAMO - 1) : hasta
      try {
        total += await importarComprobantesLocal(supabase, local, d, h)
      } catch (e) {
        console.error(`  ${local} ${d} a ${h}: ${e instanceof Error ? e.message : String(e)}`)
      }
    }
    console.log(`${local}: ${total} comprobantes`)
  }
}

main().catch(e => { console.error(e); process.exit(1) })
