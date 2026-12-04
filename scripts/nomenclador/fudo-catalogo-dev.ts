// Trae el catálogo de Fudo de cada local a fudo_catalogo en la base de DEV
// (Nomenclador v2 · T2), igual que el cron y el botón «Traer ahora».
//
//   npx tsx scripts/nomenclador/fudo-catalogo-dev.ts              (todos los locales con Fudo)
//   npx tsx scripts/nomenclador/fudo-catalogo-dev.ts "YA! PARAGUAY"
//
// Solo lee Fudo. Se niega a correr si .env.local no apunta a dev.
import { readFileSync } from 'node:fs'

const REF_DEV = 'fafckqysyvtlslfnpzrh'

for (const linea of readFileSync('.env.local', 'utf8').split(/\r?\n/)) {
  const m = /^([A-Z0-9_]+)=(.*)$/.exec(linea)
  if (m && process.env[m[1]] === undefined) process.env[m[1]] = m[2].replace(/^"|"$/g, '')
}
if (!(process.env.NEXT_PUBLIC_SUPABASE_URL ?? '').includes(REF_DEV)) {
  console.error(`No es dev (${process.env.NEXT_PUBLIC_SUPABASE_URL}). No hago nada.`)
  process.exit(1)
}

async function main() {
  // Import tardío: lib/fudo lee las credenciales de process.env, ya cargado.
  const { traerCatalogos, resumirCatalogo } = await import('../../lib/nomenclador/fudoCatalogo')
  const locales = process.argv.slice(2)
  const t0 = Date.now()
  const r = await traerCatalogos({ locales: locales.length ? locales : undefined, limiteMs: 10 * 60_000 })
  for (const l of r.locales) {
    console.log(l.ok
      ? `${l.local}: ${l.productos} productos, ${l.nuevos} nuevos, ${l.renombrados} con otro nombre`
      : `${l.local}: ${l.error}`)
  }
  console.log(`${resumirCatalogo(r)} (${Math.round((Date.now() - t0) / 1000)} s)`)
}

main().catch(e => { console.error(e); process.exit(1) })
