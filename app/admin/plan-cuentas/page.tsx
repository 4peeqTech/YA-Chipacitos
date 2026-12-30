import { redirect } from 'next/navigation'
import { ACCIONES } from '@/lib/permisos/catalogo'
import { puede } from '@/lib/permisos/acceso'
import { cargarAcceso } from '@/lib/permisos/servidor'
import { createClientTipado } from '@/lib/supabase/server'
import { COLUMNAS_PLAN, armarPlan } from '@/lib/gastos/plan'
import type { CambioPlan } from '@/lib/gastos/planEditar'
import PlanCuentasClient from './PlanCuentasClient'

export const metadata = {
  title: 'Plan de cuentas | YA! Chipacitos',
  description: 'Las cuentas con las que se clasifican los gastos y los movimientos de plata.',
}

export default async function PlanCuentasPage() {
  const { acceso } = await cargarAcceso()
  if (!acceso) redirect('/login')
  // Reservada: un Admin no la tiene por ser Admin.
  const edita = puede(acceso, ACCIONES.editarPlanCuentas)

  const supabase = await createClientTipado()
  const [plan, lineas, cambios] = await Promise.all([
    supabase.from('plan_cuentas').select(COLUMNAS_PLAN).order('orden'),
    edita ? supabase.from('tablero_comportamiento').select('tablero, agrupacion, comportamiento, orden').order('orden') : null,
    edita ? supabase.rpc('plan_cuentas_cambios', { p_limite: 100 }) : null,
  ])
  for (const r of [plan, lineas, cambios]) if (r?.error) console.error(r.error)
  return (
    <PlanCuentasClient
      plan={armarPlan(plan.data ?? [])}
      error={plan.error != null}
      edicion={edita ? { lineas: lineas?.data ?? [], cambios: cambios?.error ? null : ((cambios?.data ?? []) as CambioPlan[]) } : null}
    />
  )
}
