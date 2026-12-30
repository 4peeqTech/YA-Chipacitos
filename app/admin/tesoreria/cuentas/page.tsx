import { createClientTipado } from '@/lib/supabase/server'
import { hoyISOArgentina } from '@/lib/fechas'
import CuentasClient from './CuentasClient'
import { TIPOS_PLAN_INGRESO, esCuentaDeIngreso } from '@/lib/gastos/formas'
import type { CobrosFudoEstado, CuentaPlanIngreso, CuentaResumen, LineaCuenta, PagoSinCuenta } from './tipos'

export const metadata = {
  title: 'Cuentas | YA! Chipacitos',
  description: 'Cajas, bancos, Mercado Pago y tarjetas, con su saldo al día.',
}

function ultimoDiaDelMes(mes: string): string {
  const [a, m] = mes.split('-').map(Number)
  const d = new Date(Date.UTC(a, m, 0)).getUTCDate()
  return `${mes}-${String(d).padStart(2, '0')}`
}

export default async function CuentasPage({
  searchParams,
}: {
  searchParams: Promise<Record<string, string | string[] | undefined>>
}) {
  const supabase = await createClientTipado()
  const params = await searchParams
  const hoy = hoyISOArgentina()
  const mesHoy = hoy.slice(0, 7)
  const cuentaId = typeof params.cuenta === 'string' ? params.cuenta : null
  const mesParam = typeof params.mes === 'string' && /^\d{4}-(0[1-9]|1[0-2])$/.test(params.mes) ? params.mes : mesHoy
  const mes = mesParam > mesHoy ? mesHoy : mesParam

  const [resumen, { data: unidades }, sinCuenta, sinMapear, { data: log }, { data: avisos }, { data: planIngreso }] = await Promise.all([
    supabase.rpc('cuentas_resumen'),
    supabase.from('locales_config').select('sucursal, orden').order('orden'),
    supabase.rpc('cuentas_pagos_sin_cuenta'),
    supabase.rpc('cuentas_fudo_sin_mapear'),
    supabase.from('fudo_cobros_sync').select('local, creado_en, ok, error').order('creado_en', { ascending: false }).limit(200),
    // G9: cobros de Fudo que cambiaron un mes cerrado.
    supabase.from('fudo_cobros_sync').select('id, local, meses_cerrados')
      .not('meses_cerrados', 'is', null).is('aviso_visto_en', null).order('creado_en', { ascending: false }).limit(50),
    // T6: a qué cuentas del plan puede ir un ingreso (aportes, préstamos).
    supabase.from('plan_cuentas').select('codigo, nombre, tipo').eq('imputable', true).eq('activa', true)
      .in('tipo', [...TIPOS_PLAN_INGRESO]).order('codigo'),
  ])
  // G7: el último intento de cada local (bien o con error) y el último bueno.
  const ultimo = new Map<string, { ok: boolean; error: string | null }>()
  let ultimaOk: string | null = null
  for (const l of log ?? []) {
    if (!ultimo.has(l.local)) ultimo.set(l.local, { ok: l.ok, error: l.error })
    if (l.ok && !ultimaOk) ultimaOk = l.creado_en
  }
  const cobrosFudo: CobrosFudoEstado = {
    sinMapear: (sinMapear.data ?? []).map(s => ({ local: s.local, medio: s.medio, importe: Number(s.importe) })),
    ultimaOk,
    conError: [...ultimo.entries()].filter(([, u]) => !u.ok).map(([local]) => local),
    mesCerrado: avisos && avisos.length > 0
      ? {
          ids: avisos.map(a => a.id),
          locales: [...new Set(avisos.map(a => a.local))].sort(),
          meses: [...new Set(avisos.flatMap(a => a.meses_cerrados ?? []))].sort(),
        }
      : null,
  }

  let lineas: LineaCuenta[] | null = null
  let errorLineas: string | null = null
  if (cuentaId) {
    const { data, error } = await supabase.rpc('cuentas_movimientos', {
      p_cuenta: cuentaId, p_desde: `${mes}-01`, p_hasta: ultimoDiaDelMes(mes),
    })
    if (error) errorLineas = 'No pudimos traer los movimientos. Recargá la página.'
    else lineas = (data ?? []) as LineaCuenta[]
  }

  return (
    <CuentasClient
      cuentas={(resumen.data ?? []) as CuentaResumen[]}
      errorCarga={resumen.error ? 'No pudimos traer las cuentas. Recargá la página.' : null}
      ordenUnidades={(unidades ?? []).map(u => u.sucursal)}
      cuentaId={cuentaId}
      planIngreso={((planIngreso ?? []) as CuentaPlanIngreso[]).filter(c => esCuentaDeIngreso(c.codigo))}
      mes={mes}
      mesHoy={mesHoy}
      hoy={hoy}
      lineas={lineas}
      errorLineas={errorLineas}
      sinCuenta={(sinCuenta.data ?? []) as PagoSinCuenta[]}
      cobrosFudo={cobrosFudo}
    />
  )
}
