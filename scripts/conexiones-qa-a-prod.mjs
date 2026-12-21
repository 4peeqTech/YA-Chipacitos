// Salida de diciembre 2026: copia las conexiones de Fudo (8 locales) y de Posberry (mayorista,
// Goya, Ituzaingó) de la base de prueba a producción. Las claves de Fudo que hay en las variables
// de Vercel están vencidas (probado el 21-12: Fudo responde 401 o faltan); las buenas son las
// que se cargaron en Integraciones de QA, cifradas en Vault.
//
//   node scripts/conexiones-qa-a-prod.mjs --prod-env <archivo>             → ensayo: lee QA y prueba Fudo, no escribe
//   node scripts/conexiones-qa-a-prod.mjs --prod-env <archivo> --aplicar   → además las guarda en producción
//
// <archivo>: las variables de producción (`vercel env pull <archivo> --environment=production`).
// La base de prueba sale de .env.local. Nunca muestra una clave. Va después de las migraciones
// (las tablas de conexiones son nuevas en producción).
import fs from 'node:fs'
import { createClient } from '@supabase/supabase-js'

const REF_DEV = 'fafckqysyvtlslfnpzrh'
const REF_PROD = 'ahlpthzsjipdpcnjbfdk'
const aplicar = process.argv.includes('--aplicar')
const i = process.argv.indexOf('--prod-env')
if (i < 0 || !process.argv[i + 1]) { console.error('Falta --prod-env <archivo con las variables de producción>.'); process.exit(1) }

function leerEnv(ruta) {
  const env = {}
  for (const l of fs.readFileSync(ruta, 'utf8').split(/\r?\n/)) {
    const m = l.match(/^([A-Z0-9_]+)=(.*)$/)
    if (m) env[m[1]] = m[2].trim().replace(/^["']|["']$/g, '')
  }
  return env
}
const dev = leerEnv('.env.local')
const prod = leerEnv(process.argv[i + 1])
if (!dev.NEXT_PUBLIC_SUPABASE_URL?.includes(REF_DEV)) { console.error('.env.local no apunta a la base de prueba.'); process.exit(1) }
if (!prod.NEXT_PUBLIC_SUPABASE_URL?.includes(REF_PROD)) { console.error('El archivo de --prod-env no es de producción.'); process.exit(1) }

const opciones = { auth: { persistSession: false, autoRefreshToken: false } }
const qa = createClient(dev.NEXT_PUBLIC_SUPABASE_URL, dev.SUPABASE_SERVICE_ROLE_KEY, opciones)
const pr = createClient(prod.NEXT_PUBLIC_SUPABASE_URL, prod.SUPABASE_SERVICE_ROLE_KEY, opciones)
const esperar = ms => new Promise(r => setTimeout(r, ms))

async function probarFudo(apiKey, apiSecret) {
  for (let intento = 1; intento <= 3; intento++) {
    const res = await fetch('https://auth.fu.do/api', {
      method: 'POST', headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify({ apiKey, apiSecret }),
    })
    // 429 es límite de pedidos, no rechazo: se espera y se reintenta.
    if (res.status !== 429) return res.status
    await esperar(20000)
  }
  return 429
}

const tablasProd = await pr.from('fudo_conexiones').select('id', { count: 'exact', head: true })
if (tablasProd.error) {
  console.log('Producción: las tablas de conexiones todavía no existen (normal antes de aplicar las migraciones).')
  if (aplicar) { console.error('Primero las migraciones. No se hizo nada.'); process.exit(1) }
}
console.log(aplicar ? '— Se guardan en producción —' : '— Ensayo: no se escribe nada —')

let fallas = 0
const { data: fudo, error: e1 } = await qa.from('fudo_conexiones').select('local').order('local')
if (e1) throw e1
for (const { local } of fudo) {
  const { data: c, error } = await qa.rpc('fudo_conexion_leer', { p_local: local })
  const cred = c?.[0]
  if (error || !cred?.api_key || !cred?.api_secret) { console.log('Fudo', local.padEnd(16), 'no se pudo leer en QA'); fallas++; continue }
  const status = await probarFudo(cred.api_key, cred.api_secret)
  if (status === 401 || status === 403) { console.log('Fudo', local.padEnd(16), 'RECHAZADA por Fudo: no se copia'); fallas++; continue }
  if (aplicar) {
    const { error: eg } = await pr.rpc('fudo_conexion_guardar', {
      p_local: local, p_api_key: cred.api_key, p_api_secret: cred.api_secret,
      p_probada_ok: status === 200 ? true : null,
      p_probada_error: status === 200 ? null : `Fudo respondió ${status}: se prueban en la próxima actualización.`,
    })
    if (eg) { console.log('Fudo', local.padEnd(16), 'ERROR al guardar:', eg.message); fallas++; continue }
  }
  console.log('Fudo', local.padEnd(16), status === 200 ? 'aceptada por Fudo' : `Fudo respondió ${status}`, aplicar ? '· guardada' : '')
  await esperar(1500)
}

const { data: posb, error: e2 } = await qa.from('posberry_conexiones').select('uso, local').order('uso').order('local')
if (e2) throw e2
for (const { uso, local } of posb) {
  const nombre = uso === 'mayorista' ? 'mayorista' : local
  const { data: c, error } = await qa.rpc('posberry_conexion_leer', { p_uso: uso, p_local: local })
  const cred = c?.[0]
  if (error || !cred?.api_key || !cred?.api_secret) { console.log('Posberry', nombre.padEnd(16), 'no se pudo leer en QA'); fallas++; continue }
  if (aplicar) {
    // Sin probar acá: la primera importación las prueba y marca el resultado en la pantalla.
    const { error: eg } = await pr.rpc('posberry_conexion_guardar', {
      p_uso: uso, p_local: local, p_api_key: cred.api_key, p_api_secret: cred.api_secret, p_probada_ok: null, p_probada_error: null,
    })
    if (eg) { console.log('Posberry', nombre.padEnd(16), 'ERROR al guardar:', eg.message); fallas++; continue }
  }
  console.log('Posberry', nombre.padEnd(16), aplicar ? 'guardada' : 'leída en QA')
}
console.log(fallas ? `${fallas} con problemas: revisarlas en Integraciones de producción.` : 'Todas bien.')
process.exit(fallas ? 2 : 0)
