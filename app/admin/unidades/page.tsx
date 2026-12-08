import { createClientTipado } from '@/lib/supabase/server'
import UnidadesClient from './UnidadesClient'
export const metadata = { title: 'Unidades y razones sociales | YA! Chipacitos' }
export default async function UnidadesPage() {
  const supabase = await createClientTipado()
  const [{ data: unidades }, { data: razones }] = await Promise.all([
    supabase.from('locales_config').select('id, sucursal, activo, orden, tipo, razon_social_id, cuenta_local_id').order('orden'),
    supabase.from('razones_sociales').select('id, nombre, condicion_iva, activo').order('nombre'),
  ])
  return <UnidadesClient unidadesIniciales={unidades ?? []} razonesIniciales={razones ?? []} />
}
