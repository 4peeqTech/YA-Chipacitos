import { createClientTipado } from '@/lib/supabase/server'
import MediosFudoClient, { type MedioFudo, type CuentaMedio } from './MediosFudoClient'

export const metadata = {
  title: 'Medios de pago | YA! Chipacitos',
  description: 'A qué cuenta entra lo que cada local cobra en Fudo o Posberry, por medio de pago.',
}

export default async function MediosFudoPage() {
  const supabase = await createClientTipado()
  const [medios, cuentas, sinMapear, ultimas] = await Promise.all([
    supabase.from('cuentas_medios_fudo').select('id, local, medio, cuenta_id, no_suma, dias_acreditacion').order('local').order('medio'),
    supabase.from('cajas').select('id, nombre, tipo, unidad, activo').neq('tipo', 'tarjeta').order('nombre'),
    supabase.rpc('cuentas_fudo_sin_mapear'),
    supabase.from('fudo_cobros_sync').select('local, creado_en, ok').eq('ok', true).order('creado_en', { ascending: false }).limit(200),
  ])
  const importe = new Map((sinMapear.data ?? []).map(s => [s.id, Number(s.importe)]))
  const ultimo = new Map<string, string>()
  for (const u of ultimas.data ?? []) if (!ultimo.has(u.local)) ultimo.set(u.local, u.creado_en)
  return (
    <MediosFudoClient
      medios={(medios.data ?? []).map(m => ({ ...m, importe60: importe.get(m.id) ?? null })) as MedioFudo[]}
      cuentas={((cuentas.data ?? []) as CuentaMedio[]).filter(c => c.activo !== false)}
      ultimaImportacion={Object.fromEntries(ultimo)}
      errorCarga={medios.error ? 'No pudimos traer los medios. Recargá la página.' : null}
    />
  )
}
