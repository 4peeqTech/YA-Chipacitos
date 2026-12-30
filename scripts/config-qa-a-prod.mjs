// T11 · Salida de diciembre 2026: copia la configuración y las clasificaciones de QA a producción.
//
//   node scripts/config-qa-a-prod.mjs > cuerpo.sql
//
// Lee la base de prueba (.env.local) y escribe por la salida el SQL que lleva esa configuración. No se conecta
// a producción ni abre o cierra la transacción: eso lo hace scripts/salida-2026-12.sh config (ensayo con
// ROLLBACK; con --aplicar, COMMIT), y salida-2026-12.sh ensayar lo corre junto con las migraciones.
// Lo que hizo queda en la tabla temporal config_cambios.
//
// Reglas:
// - Solo agrega lo que falta y completa lo vacío. Nunca pisa algo ya cargado en producción: se puede repetir.
// - Los proveedores se buscan por nombre en producción, donde a veces se llaman distinto («POLIINSUMOS (FRAMAP)»).
//   Solo se crean los que necesita un vínculo de Fudo o que tienen cuenta o plazo cargados.
// - No copia: gastos cargados a mano, pagos, movimientos, cheques, cobros, liquidaciones ni saldos iniciales
//   (los carga Ceci ese día), ni lo que se cargó de prueba en la reunión del 23-12 (NO_COPIAR).
// - El plan de cuentas y las líneas del Resumen sí se corrigen: queda lo que se editó en QA, salvo lo que una persona
//   ya cambió en producción.
import fs from 'node:fs'
import { createClient } from '@supabase/supabase-js'

const REF_DEV = 'fafckqysyvtlslfnpzrh'
const NO_COPIAR = { proveedores: ['Nico', 'DPEC'], recurrentes: ['DPEC'] }

const env = {}
for (const l of fs.readFileSync('.env.local', 'utf8').split(/\r?\n/)) {
  const m = l.match(/^([A-Z0-9_]+)=(.*)$/)
  if (m) env[m[1]] = m[2].trim().replace(/^["']|["']$/g, '')
}
if (!env.NEXT_PUBLIC_SUPABASE_URL?.includes(REF_DEV)) { console.error('.env.local no apunta a la base de prueba.'); process.exit(1) }
const qa = createClient(env.NEXT_PUBLIC_SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, { auth: { persistSession: false, autoRefreshToken: false } })

async function leer(tabla, columnas, orden, filtrar = q => q) {
  const filas = []
  for (let desde = 0; ; desde += 1000) {
    const { data, error } = await filtrar(qa.from(tabla).select(columnas)).order(orden).range(desde, desde + 999)
    if (error) { console.error(`No se pudo leer ${tabla} de QA: ${error.message}`); process.exit(1) }
    filas.push(...data)
    if (data.length < 1000) return filas
  }
}

const [proveedores, razones, cajas, locales, medios, formas, equivalencias, vinculos, gastos, recurrentes, clientes, plan, tablero, apagadas] = await Promise.all([
  leer('proveedores', 'id, nombre, cuit, cuenta, plazo_dias, plazos_cuotas, tipo, estado', 'id'),
  leer('razones_sociales', 'id, nombre, cuit, condicion_iva', 'id', q => q.eq('activo', true)),
  leer('cajas', 'id, nombre, tipo, unidad, razon_social_id, banco, alias_cbu, dia_cierre', 'id', q => q.eq('activo', true)),
  leer('locales_config', 'sucursal, razon_social_id, cuenta_local_id', 'sucursal'),
  leer('cuentas_medios_fudo', 'local, medio, cuenta_id, no_suma, dias_acreditacion', 'id'),
  leer('formas_pago', 'nombre, tipo, activo', 'nombre'),
  leer('gastos_fudo_equivalencias', 'etiqueta, texto, cuenta', 'etiqueta'),
  leer('gastos_fudo_proveedores', 'etiqueta, texto, proveedor_id, no_es_proveedor', 'etiqueta'),
  leer('gastos', 'local, fudo_id, fudo_proveedor, cuenta, cuenta_automatica', 'id', q => q.eq('origen', 'fudo')),
  leer('gastos_recurrentes', '*', 'id', q => q.eq('activo', true)),
  leer('clientes', 'posberry_id, nombre, local', 'id', q => q.not('local', 'is', null).not('posberry_id', 'is', null)),
  leer('plan_cuentas', '*', 'codigo'),
  leer('tablero_comportamiento', '*', 'agrupacion'),
  leer('historial_cambios', 'registro_id, despues', 'id', q => q.eq('tabla', 'plan_cuentas').eq('despues->>activa', 'false').not('despues->pasa_a', 'is', null)),
])
if (!proveedores.length || !cajas.length || !gastos.length) { console.error('QA vino vacía: no se arma nada.'); process.exit(1) }

const por = (filas, campo = 'nombre') => new Map(filas.map(f => [f.id, f[campo]]))
const nombreProv = por(proveedores), nombreCaja = por(cajas), nombreRazon = por(razones), cuitRazon = por(razones, 'cuit')
const vinculados = new Set(vinculos.map(v => v.proveedor_id))

const datos = {
  proveedores: proveedores
    .filter(p => p.estado === 'activo' && !NO_COPIAR.proveedores.includes(p.nombre))
    .filter(p => vinculados.has(p.id) || p.cuenta || p.plazo_dias != null || p.plazos_cuotas)
    .map(({ nombre, cuit, cuenta, plazo_dias, plazos_cuotas, tipo }) => ({ nombre, cuit, cuenta, plazo_dias, plazos_cuotas, tipo })),
  razones: razones.map(({ nombre, cuit, condicion_iva }) => ({ nombre, cuit, condicion_iva })),
  // Sin saldo inicial, a propósito.
  cajas: cajas.map(c => ({ nombre: c.nombre, tipo: c.tipo, unidad: c.unidad, banco: c.banco, alias_cbu: c.alias_cbu, dia_cierre: c.dia_cierre, razon: nombreRazon.get(c.razon_social_id) ?? null, razon_cuit: cuitRazon.get(c.razon_social_id) ?? null })),
  locales: locales.map(l => ({ sucursal: l.sucursal, razon: nombreRazon.get(l.razon_social_id) ?? null, razon_cuit: cuitRazon.get(l.razon_social_id) ?? null, cuenta_local: nombreCaja.get(l.cuenta_local_id) ?? null })),
  medios: medios.map(m => ({ local: m.local, medio: m.medio, cuenta: nombreCaja.get(m.cuenta_id) ?? null, no_suma: m.no_suma, dias: m.dias_acreditacion })),
  formas,
  equivalencias,
  vinculos: vinculos.map(v => ({ etiqueta: v.etiqueta, texto: v.texto, proveedor: nombreProv.get(v.proveedor_id) ?? null, no_es: v.no_es_proveedor })),
  // Todos los nombres de Fudo: los que en producción se llaman igual que un proveedor se vinculan, como en QA.
  nombres: [...new Set(gastos.map(g => g.fudo_proveedor?.trim()).filter(Boolean))],
  a_mano: gastos.filter(g => g.cuenta && !g.cuenta_automatica).map(({ local, fudo_id, cuenta }) => ({ local, fudo_id, cuenta })),
  recurrentes: recurrentes.filter(r => !NO_COPIAR.recurrentes.includes(r.nombre)).map(r => ({
    ...r, proveedor: nombreProv.get(r.proveedor_id) ?? null, cuenta_debito: nombreCaja.get(r.cuenta_debito_id) ?? null,
  })),
  clientes,
  plan,
  tablero,
  // A qué cuenta pasó lo que usaba cada una al apagarla en QA: en producción pasa a la misma. Vale la última vez.
  pasa_a: Object.fromEntries(apagadas.map(h => [h.registro_id, h.despues.pasa_a.cuenta])),
}
const json = JSON.stringify(datos)
if (json.includes('$datos$')) { console.error('Los datos de QA no se pueden armar en SQL.'); process.exit(1) }

process.stdout.write(`-- Configuración de QA a producción (T11). Generado por scripts/config-qa-a-prod.mjs.
create temp table config_cambios (n serial, que text, detalle text) on commit drop;
create temp table config_datos on commit drop as select $datos$${json}$datos$::jsonb as d;
${fs.readFileSync(new URL('../docs/salida-2026-12/config.sql', import.meta.url), 'utf8')}`)
